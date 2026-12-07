#!/usr/bin/env python3
import base64
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

IAMCREDENTIALS = "https://iamcredentials.googleapis.com/v1"
SCOPE = "https://www.googleapis.com/auth/cloud-platform"
BAD = set("$#'\"")
RETRY_DELAYS = [1, 2, 4]
USAGE = "usage: iss-secrets --out DIR [?]NAME[=FILE]... [--save NAME=FILE --keep N]... [--every SECONDS]\n"


class Failure(Exception):
    def __init__(self, name, reason, missing=False):
        super().__init__(reason)
        self.name = name
        self.reason = reason
        self.missing = missing


def google_message(error):
    try:
        body = json.loads(error.read())
    except (ValueError, OSError):
        return ""
    if isinstance(body.get("error"), dict):
        return body["error"].get("message", "")
    return body.get("error_description") or body.get("error") or ""


def call(name, url, headers, data=None):
    request = urllib.request.Request(url, data=data, headers=headers)
    for delay in RETRY_DELAYS + [None]:
        try:
            with urllib.request.urlopen(request, timeout=10) as response:
                return json.loads(response.read())
        except urllib.error.HTTPError as e:
            message = google_message(e)
            failure = Failure(name, "HTTP %d" % e.code + (": " + message if message else ""), e.code == 404)
            if e.code != 429 and e.code < 500:
                raise failure
        except (urllib.error.URLError, OSError) as e:
            failure = Failure(name, str(getattr(e, "reason", e)))
        except ValueError:
            raise Failure(name, "bad response")
        if delay is None:
            raise failure
        time.sleep(delay)


def load_config():
    path = os.environ.get("ISS_WIF_CONFIG", "")
    try:
        with open(path) as f:
            config = json.load(f)
        impersonation = config["service_account_impersonation_url"]
        email = re.search(r"/serviceAccounts/([^/:]+):generateAccessToken$", impersonation).group(1)
        project = re.fullmatch(r"[^@]+@([^.]+)\.iam\.gserviceaccount\.com", email).group(1)
        return config, impersonation, project
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        raise Failure("config", "cannot read the workload identity config %s" % (path or "(ISS_WIF_CONFIG unset)"))


def access_token(config, impersonation):
    try:
        with open(config["credential_source"]["file"]) as f:
            subject = f.read().strip()
    except (OSError, KeyError, TypeError):
        raise Failure("token", "cannot read the service account token")
    form = urllib.parse.urlencode({
        "grant_type": "urn:ietf:params:oauth:grant-type:token-exchange",
        "audience": config["audience"],
        "scope": SCOPE,
        "requested_token_type": "urn:ietf:params:oauth:token-type:access_token",
        "subject_token_type": config["subject_token_type"],
        "subject_token": subject,
    }).encode()
    sts_url = os.environ.get("ISS_STS_URL", config["token_url"])
    federated = call("sts", sts_url, {"Content-Type": "application/x-www-form-urlencoded"}, form).get("access_token")
    if not federated:
        raise Failure("sts", "bad response")
    iam_base = os.environ.get("ISS_IAMCREDENTIALS_URL", IAMCREDENTIALS)
    url = iam_base + impersonation[len(IAMCREDENTIALS):] if impersonation.startswith(IAMCREDENTIALS) else impersonation
    headers = {"Authorization": "Bearer " + federated, "Content-Type": "application/json"}
    token = call("iamcredentials", url, headers, json.dumps({"scope": [SCOPE]}).encode()).get("accessToken")
    if not token:
        raise Failure("iamcredentials", "bad response")
    return token


def secretmanager():
    return os.environ.get("ISS_SECRETMANAGER_URL", "https://secretmanager.googleapis.com/v1")


def check(name, value):
    if not value:
        raise Failure(name, "empty", True)
    if any(c in BAD or c.isspace() for c in value):
        raise Failure(name, "bad character")
    return value


def read_secret(project, token, name):
    url = "%s/projects/%s/secrets/%s/versions/latest:access" % (secretmanager(), project, name)
    body = call(name, url, {"Authorization": "Bearer " + token})
    try:
        value = base64.b64decode(body["payload"].get("data", "")).decode("utf-8")
    except (ValueError, KeyError, TypeError, AttributeError):
        raise Failure(name, "bad response")
    return check(name, value)


def save_secret(project, token, name, path, keep):
    try:
        with open(path) as f:
            value = f.read()
    except FileNotFoundError:
        return
    except OSError as e:
        raise Failure(name, e.strerror or str(e))
    if not value:
        return
    check(name, value)
    try:
        if read_secret(project, token, name) == value:
            return
    except Failure as e:
        if not e.missing:
            raise
    auth = {"Authorization": "Bearer " + token, "Content-Type": "application/json"}
    secret = "%s/projects/%s/secrets/%s" % (secretmanager(), project, name)
    data = base64.b64encode(value.encode("utf-8")).decode()
    added = call(name, secret + ":addVersion", auth, json.dumps({"payload": {"data": data}}).encode())
    sys.stderr.write("iss-secrets: %s: saved version %s\n" % (name, str(added.get("name", "")).rsplit("/", 1)[-1]))
    sys.stderr.flush()
    listing = call(name, secret + "/versions?filter=" + urllib.parse.quote("state:ENABLED"), auth)
    versions = sorted(listing.get("versions", []), key=lambda v: v.get("createTime", ""), reverse=True)
    for version in versions[keep:]:
        number = version["name"].rsplit("/", 1)[-1]
        call(name, "%s/versions/%s:destroy" % (secret, number), auth, b"{}")


def write(out, file, value):
    path = os.path.join(out, file)
    try:
        with open(path) as f:
            if f.read() == value:
                return
    except OSError:
        pass
    tmp = os.path.join(out, ".%s.tmp" % file)
    try:
        os.unlink(tmp)
    except FileNotFoundError:
        pass
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o400)
    with os.fdopen(fd, "w") as f:
        f.write(value)
    os.replace(tmp, path)


def run_round(out, specs, saves):
    config, impersonation, project = load_config()
    token = access_token(config, impersonation)
    values = {}
    for name, file, optional in specs:
        try:
            values[file] = read_secret(project, token, name)
        except Failure as e:
            if not (optional and e.missing):
                raise
    for file, value in values.items():
        write(out, file, value)
    for name, file, keep in saves:
        save_secret(project, token, name, os.path.join(out, file), keep)


def spec(arg):
    name, _, file = arg.partition("=")
    if not re.fullmatch(r"[A-Za-z0-9_-]+", name) or (file and not re.fullmatch(r"[A-Za-z0-9_.-]+", file)) or file.startswith("."):
        return None
    return name, file or name


def number(value):
    try:
        n = int(value)
    except ValueError:
        return None
    return n if n >= 1 else None


def parse(argv):
    out, every, keep, specs, saves = None, None, None, [], []
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("--out", "--every", "--keep", "--save"):
            if i + 1 >= len(argv):
                return None
            value = argv[i + 1]
            if arg == "--out":
                out = value
            elif arg == "--every":
                every = number(value)
                if every is None:
                    return None
            elif arg == "--keep":
                keep = number(value)
                if keep is None:
                    return None
            else:
                parsed = spec(value)
                if parsed is None:
                    return None
                saves.append(parsed)
            i += 2
            continue
        parsed = spec(arg[1:] if arg.startswith("?") else arg)
        if parsed is None:
            return None
        specs.append(parsed + (arg.startswith("?"),))
        i += 1
    if not out or not (specs or saves) or (saves and keep is None) or (keep is not None and not saves):
        return None
    return out, every, specs, [s + (keep,) for s in saves]


def report(e):
    sys.stderr.write("iss-secrets: %s: %s\n" % (e.name, e.reason))
    sys.stderr.flush()


def main():
    parsed = parse(sys.argv[1:])
    if parsed is None:
        sys.stderr.write(USAGE)
        sys.exit(2)
    out, every, specs, saves = parsed
    os.umask(0o077)
    try:
        run_round(out, specs, saves)
    except Failure as e:
        report(e)
        sys.exit(1)
    while every:
        time.sleep(every)
        try:
            run_round(out, specs, saves)
        except Failure as e:
            report(e)


if __name__ == "__main__":
    main()
