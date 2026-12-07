FROM python:3.13-alpine@sha256:9ef1a599f863231c3d91e941389bfdc4a2d6070557243d54df1a4e57015b960e
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
COPY --chmod=0555 iss_secrets.py /usr/local/bin/iss-secrets
USER 65532:65532
ENTRYPOINT ["/usr/local/bin/iss-secrets"]
