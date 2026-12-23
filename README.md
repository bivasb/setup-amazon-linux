# Amazon Linux Application Setup

**Explore Node.js deployment with Apache, PM2 and HTTPS provisioning.**

For cloud developers.

Provision an Amazon Linux host for Node.js with Apache reverse proxy, PM2, and an HTTPS certificate workflow.

## How it works

```mermaid
flowchart TD
    A[Review script and inputs] --> B[Install dependencies]
    B --> C[Node.js app and PM2]
    B --> D[Apache virtual host]
    D -->|Reverse proxy| C
    E[DNS ready] --> F[Review certificate helper]
    F --> G[Certbot HTTPS]
    G --> D
```

## 🧩 What it configures

- Git, Python tooling, Node.js 20 through NVM, and PM2.
- Apache, a virtual host, and a reverse proxy to your application port.
- A sample Node.js server and helper scripts in the current user's home directory.
- Certbot and a separate certificate-completion step.

## 🚀 Usage

Inspect the script first. It changes system packages, Apache, process startup, firewall rules, and root's scheduled tasks. It is not a dry run.

```sh
git clone https://github.com/bivasb/setup-amazon-linux.git
cd setup-amazon-linux
export CERTBOT_EMAIL='you@example.com'
bash setup-amazon-linux.sh app.example.com 3001
```

Configure your own DNS record before completing certificate setup. Inspect the generated `~/complete-ssl-setup.sh` before use. See [multiple application setup](SETUP-MULTIPLE-SERVERS.md) for the Apache pattern.

## 🔒 Deployment review

This is a provisioning example, not a hardened infrastructure template. Review firewall choices, generated shell scripts, service bindings, and cron changes for your environment. Keep cloud credentials, SSH keys, host inventories, and production configuration outside Git. Prefer IAM roles for application access to AWS.

The generated certificate helper and deployment behavior were not tested on a live host during this cleanup.

## License

Original code is provided under the [MIT license](LICENSE). Third-party components and media retain their own licenses and rights.

---

[More engineering projects](https://github.com/bivasb)
