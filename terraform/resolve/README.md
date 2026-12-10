# `terraform/resolve`

Offline root that runs only `modules/vm-config` (no providers, no credentials,
local state in `.deploy/resolve.tfstate`) and exports its `ansible` output.

```bash
make resolve          # writes .deploy/resolved.json
```

Every Makefile target that runs a playbook depends on `.deploy/resolved.json`
and regenerates it when `config/config.json` or the module changes. When you
run `ansible-playbook` directly, run `make resolve` first.
