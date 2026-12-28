# Instal Operately on a single host

This guide will walk you through the steps to install Operately on a single host.

Pre-requisites:

- [Pick a server](#pick-a-server)
- [Point a domain to your server](#point-a-domain-to-your-server)
- [Set up mail server](#set-up-mail-server)

Installation steps:

- [Install Docker and Docker Compose](#install-docker-and-docker-compose)
- [Download the latest release of Operately](#download-the-latest-release-of-operately)
- [Configure Operately](#configure-operately)
- [Start Operately](#start-operately)

## Pre-requisites

### Pick a server

Pick a machine to host Operately. If you need one in the cloud, we recommend checking out 
[DigitalOcean](https://www.digitalocean.com/), [Linode](https://www.linode.com/), or 
[Hetzer](https://www.hetzner.com/). 

The minimum requirements are 2GB of RAM and 1 CPU which should be enough for a team up 
to 30 people. For larger teams, we recommend 8GB of RAM and 4 CPUs.

### Point a domain to your server

Point a domain to your server. You can use a subdomain like `operately.example.com` or a
root domain like `example.com`. You need to configure the DNS records to point to the IP
address of your server. Make sure it's a straigth DNS pointer and not a proxy (e.g. Cloudflare proxy).

### Install Docker and Docker Compose

Operately is a set of Docker containers orchestrated by Docker Compose. To install Docker 
and Docker Compose, follow the instructions for your operating system:

- [Docker](https://docs.docker.com/get-docker/)
- [Docker Compose](https://docs.docker.com/compose/install/)

### Set up email delivery (optional)

Operately supports multiple email delivery methods. You can choose from:

1. **SendGrid** - A cloud-based email service. You'll need to [create a SendGrid account](https://sendgrid.com/docs/ui/account-and-settings/api-keys/) and get an API key.
2. **SMTP** - Use your own SMTP server or a third-party service like Gmail, Outlook, AWS SES, Mailgun, or any other SMTP provider.
3. **Configure later** - Skip email configuration during installation and set it up later.

For detailed SMTP configuration instructions including popular providers like AWS SES, Gmail, Outlook, and development tools like MailHog, see the [SMTP Configuration Guide](../smtp-configuration.md).

You can choose your preferred option during the installation process.

## Installation steps

### Download the latest release of Operately

Download the latest release of Operately:

```bash
wget -q https://github.com/operately/operately/releases/latest/download/operately-single-host.tar.gz
tar -xf operately-single-host.tar.gz
cd operately
```

### Run the installation script

Run the installtion script to configure Operately:

```
./install.sh
```

The script will build the Docker images and configure the environment, 
and ask you for the following information:

- **Domain**: The domain you pointed to your server (e.g. `operately.example.com`)
- **Email delivery method**: Choose between SendGrid, SMTP, or configure later
  - If you choose **SendGrid**: You'll need to provide your SendGrid API key
  - If you choose **SMTP**: You'll need to provide your SMTP server details (host, port, username, password, SSL settings)
    - For AWS SES users: Set `SMTP_PROVIDER=aws-ses` in your environment for optimized configuration
  - If you choose **Configure later**: Email delivery will be skipped and can be configured later
- **SSL certificates**: Whether you want Operately to automatically manage SSL certificates via Let's Encrypt
- **Public URL scheme**: If you decline managed certificates, choose `https` when a
  reverse proxy terminates HTTPS, or `http` for plain HTTP.

### Start Operately

Start Operately with Docker Compose:

```bash
docker compose up --wait --detach
```

Operately should now be running on your server. You can access it by navigating to the domain you
configured earlier (e.g. `https://operately.example.com`).

If you enabled managed certificates during installation, Operately will also redirect normal HTTP requests to HTTPS.
Port 80 remains available for the Let's Encrypt ACME challenge and the local container health check.

### Public URLs and reverse proxies

In `operately.env`, set `OPERATELY_HOST` to the hostname only and match the scheme
and public port to your browser's URL. Local uploads and downloads depend on these settings.

| Deployment | `OPERATELY_URL_SCHEME` | `OPERATELY_URL_PORT` | `CERT_AUTO_RENEW` |
| --- | --- | --- | --- |
| Plain HTTP | `http` | `80` | `no` |
| Operately-managed HTTPS | `https` | `443` | `yes` |
| HTTPS through a reverse proxy | `https` | `443` | `no` |

`OPERATELY_URL_PORT` defaults to 80 for HTTP and 443 for HTTPS; override it for a
custom public port. `PORT` controls the internal HTTP listener (default: 4000).

For proxy HTTPS, forward to Operately over HTTP, preserve `Host`, and set
`X-Forwarded-Proto: https`. Handle HTTPS redirects at the proxy. If it shares the
host, replace Operately's entire `ports` list in `docker-compose.yml` with an available
HTTP mapping, such as `127.0.0.1:8080:4000`, and point the proxy there. Remove any
`443:4001` mapping so the proxy can bind port 443.

By default, all clients behind a reverse proxy share its limit of 1,200 requests
per minute per app instance. To count clients separately, set
`OPERATELY_TRUSTED_PROXIES` in `operately.env` to the exact proxy IP addresses
as seen by the app, for example `OPERATELY_TRUSTED_PROXIES=10.0.0.1,10.0.0.2`.
Only list proxies you control. Configure the outer proxy to replace incoming
`X-Forwarded-For` with the client IP and each subsequent proxy to append its
peer to the same header. Operately reads the chain from right to left and
stops at the first address outside the list.

Check these settings before upgrading a proxied installation. If many users
share one IP, set `OPERATELY_IP_RATE_LIMIT_PER_MINUTE` to a higher positive
integer. This changes only the endpoint limit. MCP keeps its own limits.

After editing existing settings, remove duplicate entries and recreate the app:

```bash
docker compose up -d --force-recreate app
```

### Recovering an interrupted installation

The installer refuses to overwrite `operately.env`, preserving existing secrets.
After fixing a setup failure, keep that file and run the remaining Docker commands
from `install.sh` manually. For upgrades, use `./operately update`.

### Optional database timeout tuning

If you need to allow longer-running database operations, add `DB_TIMEOUT` to your
environment and restart Operately:

```bash
# operately.env
DB_TIMEOUT=60000
```

This value is in milliseconds. If `DB_TIMEOUT` is not set, Operately keeps its
current default database timeout behavior.
