# Operately Development Environment

This document describes how to set up a development environment for the Operately project.

## Table of Contents

- [Pre-requisites](#0-pre-requisites)
- [Clone the Repository](#1-clone-the-repository)
- [Build the development environment](#2-build-the-development-environment)
- [Start the Phoenix server](#3-start-the-phoenix-server)
- [Remote development from another machine](#remote-development-from-another-machine)
- [Trace a production JavaScript error](#trace-a-production-javascript-error)
- [Advanced Topics: Multiple Local LLM Agents](#advanced-topics-multiple-local-llm-agents)

## 0. Pre-requisites

The project uses Docker and Make to manage the development environment.
Make sure you have both installed on your machine.

- [Docker](https://docs.docker.com/get-docker/)
- [Make](https://www.gnu.org/software/make/)

Test if you have Docker installed:

```bash
$ docker --version
Docker version 24.0.0, build 24.0.0-6
```

Test if your Docker version has the `compose` plugin installed:

```bash
$ docker compose version
Docker Compose version v2.20.0
```

Test if you have Make installed:

```bash
$ make --version
GNU Make 4.3
Built for aarch64-unknown-linux-gnu
Copyright (C) 1988-2020 Free Software Foundation, Inc.
License GPLv3+: GNU GPL version 3 or later <http://gnu.org/licenses/gpl.html>
This is free software: you are free to change and redistribute it.
There is NO WARRANTY, to the extent permitted by law.
```

## 1. Clone the Repository

Clone the repository to your local machine:

```bash
git clone https://github.com/operately/operately.git
```

Change to the project directory:

```bash
cd operately
```

## 2. Build the development environment

To set up the development environment:

```bash
make dev.build
```

This command starts the development containers, installs the Elixir and Node
dependencies, compiles the app, and sets up the development database.
The first Elixir test run compiles the app for testing and sets up the test
database, including migrations.

Put settings that can change at startup in `app/config/runtime.exs`. For
example, changing the database host or test pool size should leave compiled
files reusable. Keep settings that determine which code is compiled, such as
test routes, in the build configuration.

## 3. Start the Phoenix server

To start the Phoenix server, run the following command:

```bash
make dev.server
```

The Phoenix server will start at [http://localhost:4000](http://localhost:4000).
Enter the email and password you used to create the development user to log in.

## Remote development from another machine

To open the app from another machine on your network (VPN, LAN, etc.) without SSH
port forwarding, set the host that clients use to reach the dev server in `.env`:

```bash
OPERATELY_DEV_HOST=100.64.0.5     # reachable IP or hostname
DEV_BIND_HOST=0.0.0.0             # optional; defaults to 0.0.0.0 when OPERATELY_DEV_HOST is set
```

Recreate the containers so Docker republishes the ports:

```bash
./devenv down && ./devenv up
make dev.server
```

Then open `http://<OPERATELY_DEV_HOST>:4000` from the other machine (adjust the
port if you use a non-default `PORT_OFFSET`).

`OPERATELY_DEV_HOST` is also used for Vite script URLs, hot module reloading, and
the dev server's public URL (`baseUrl`, generated links, and MCP origin checks).

**Security note:** `DEV_BIND_HOST=0.0.0.0` publishes selected dev ports on all
network interfaces: Phoenix, Vite, Storybook, and the screenshots server. Other
services stay on `127.0.0.1`, including pgweb, the S3 mock, the test server, and
the ACME dev servers. Only enable remote access on networks you trust (for
example a private VPN), and leave `DEV_BIND_HOST` unset (or at the default
`127.0.0.1`) when you do not need it.

## Trace a production JavaScript error

Production serves minified JavaScript. To trace a Sentry frame, use a clean
checkout of the commit at the end of the Sentry release name. Install that
revision's dependencies, then open `./devenv shell` and build private source maps.
Keep them outside `priv/static` because they contain source code.

```bash
cd app
out=$(mktemp -d)
npm run build:prod -- --sourcemap hidden --outDir "$out"
```

In the same shell, use the deployed script URL without query parameters and
the frame's one-based line and column. Only use a map if the script matches
the deployed bytes. Some generated runtime and vendor files have no map.

```bash
url=https://operately.example/assets/app-CvnG72Wd.js
file="$out/assets/${url##*/}"
curl -fsS --compressed "$url" -o "$out/deployed.js" &&
  cmp "$out/deployed.js" "$file" &&
  node - "$file.map" 175 1463 <<'NODE'
const { SourceMap } = require("node:module");
const { readFileSync } = require("node:fs");
const [, , path, line, column] = process.argv;
const map = new SourceMap(JSON.parse(readFileSync(path, "utf8")));
console.log(map.findOrigin(Number(line), Number(column)));
NODE
```

## Advanced Topics: Multiple Local LLM Agents

If you need to run multiple LLM agents simultaneously to build Operately, follow
[Advanced: Running Multiple Development Instances](./dev-env-multi-instance.md) for
instructions on combining git worktrees with the `PORT_OFFSET` configuration to
support multi LLM Agents.
