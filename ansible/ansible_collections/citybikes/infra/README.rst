citybikes.infra
===============

Everything **on** the VMs and **in** the Kubernetes cluster of CityBikes (k3s on the VMs in GCP, AWS or Azure, or GKE / AKS), Terraform in ``infra/`` builds them.
Ansible never talks to Terraform: what it needs comes from ``infra/config.json``, the rest from the clouds.

Install it as a package (with its dependencies, from ``galaxy.yml``), and again after every change:

.. code-block:: bash

   cd ansible
   pip install -r requirements.txt                                                  # once
   ansible-galaxy collection install ./ansible_collections/citybikes/infra --force  # after every change

Run, after ``source infra/bootstrap/terraform.env`` (the keys of the clouds):

.. code-block:: bash

   ansible-inventory --graph
   ansible-playbook citybikes.infra.secrets   # the secrets' values from .env (db-password: Terraform makes it)
   ansible-playbook citybikes.infra.access    # your SSH config
   ansible-playbook citybikes.infra.k3s       # kubernetes.managed false: k3s on the VMs, External Secrets, cert-manager, the app
   ansible-playbook citybikes.infra.managed   # kubernetes.managed true: GKE / AKS kubeconfig, Traefik, External Secrets, cert-manager, the app

Inventory: plugins ``citybikes.infra.gcp``, ``citybikes.infra.aws`` and ``citybikes.infra.azure`` (``inventory/``), from ``config.json``
and the clouds. Groups: ``bastion`` (the way in), ``k3s`` with ``control_plane`` and ``workers``.
Each VM's settings (``citybikes_vm``), how to reach it, and ``citybikes_config_file``.

The first roles of every playbook, ``config`` and ``config_validate``, load ``config.json`` into ``config_json``
and check it: JSON Schema, every VM exists, the parts fit together.
