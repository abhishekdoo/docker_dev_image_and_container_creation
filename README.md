# Ubuntu Container Dev Setup (ARM64)

**Author:** Abhishek Mishra <abhishekdoo@gmail.com>  
**License:** [GNU General Public License v3.0](LICENSE)

This guide covers the whole workflow on Docker (e.g. Docker Desktop on Apple Silicon, `aarch64`):

1. Get the base image
2. Create a base container
3. Set it up: user, Java, GCC/G++, nvm/Node, multi-version Python
4. Back it up as an image (and as a `.tar` file)
5. Clone the backup into containers `host001`, `host002` ... `host011`, each with 1 GB of RAM

Replace `username` with your chosen user name throughout.

Commands are marked **[host]** (run on your Mac or PC terminal) or **[container]** (run inside the container).

---

## 1. Get the base image  [host]

```bash
docker pull --platform linux/arm64 ubuntu:24.04
docker images ubuntu
```

On an Intel/AMD machine, use `--platform linux/amd64` instead (or leave the flag out).

---

## 2. Create the base container  [host]

```bash
docker run -dit --name devbox-base --hostname devbox-base ubuntu:24.04 bash
```

| Flag | Meaning |
|---|---|
| `-d` | Run in the background |
| `-i -t` | Keep an interactive terminal open, so `bash` doesn't exit |
| `--name` | Container name used in later commands |
| `--hostname` | Hostname shown inside the container |

Open a shell in it as root:

```bash
docker exec -it devbox-base bash
```

Useful commands:

```bash
docker ps -a                 # list containers
docker stop devbox-base      # stop
docker start devbox-base     # start again (changes inside are kept)
```

> Changes inside a container survive stop/start, but are lost if the container is **removed**.
> Section 4 makes them permanent.

---

## 3. Set up the container  [container]

Inside a minimal container you are already `root`, so `sudo` isn't needed (and isn't installed).

### 3.1 Create a user

```bash
whoami                               # should print root

useradd -m -s /bin/bash username     # -m: home dir, -s: login shell
passwd username
```

Or, for the interactive version:

```bash
apt update && apt install -y adduser
adduser username
```

Optional: give the user sudo rights:

```bash
apt install -y sudo
usermod -aG sudo username
```

Check it and switch to the user:

```bash
id username
su - username
```

Related commands:

| Task | Command |
|---|---|
| Delete user and home dir | `deluser --remove-home username` |
| Add user to a group | `usermod -aG groupname username` |
| List users | `cut -d: -f1 /etc/passwd` |

Group changes take effect after the user logs in again.

### 3.2 Install Java (OpenJDK)  (as root)

```bash
apt update
apt install -y openjdk-21-jdk-headless
```

- `-headless` skips GUI libraries, which keeps the install smaller in containers.
- Runtime only: `openjdk-21-jre-headless`. Distro default: `default-jdk-headless`.
- List available versions: `apt search openjdk | grep jdk-headless`

Check it:

```bash
java -version
javac -version
```

Set `JAVA_HOME` (as your user):

```bash
echo 'export JAVA_HOME=$(dirname $(dirname $(readlink -f $(which java))))' >> ~/.bashrc
source ~/.bashrc
echo $JAVA_HOME     # usually /usr/lib/jvm/java-21-openjdk-arm64
```

Switch between installed Java versions:

```bash
update-alternatives --config java
```

### 3.3 Install GCC and G++ (C/C++ compilers)  (as root)

`build-essential` installs `gcc`, `g++`, `make` and the C library headers in one package:

```bash
apt update
apt install -y build-essential
```

Optional extras that are often needed alongside the compilers:

```bash
apt install -y gdb cmake pkg-config      # debugger, CMake build system, library lookup
```

Check it:

```bash
gcc --version
g++ --version
make --version
```

Quick test:

```bash
printf '#include <iostream>\nint main() { std::cout << "Hello from g++\\n"; }\n' > /tmp/hello.cpp
g++ -o /tmp/hello /tmp/hello.cpp && /tmp/hello
```

#### Optional: more than one GCC version

Ubuntu 24.04 ships GCC 13 by default; other versions are available as separate packages
(list them with `apt search '^g\+\+-[0-9]+$'`). For example, to add GCC 14 next to 13:

```bash
apt install -y gcc-14 g++-14

update-alternatives --install /usr/bin/gcc gcc /usr/bin/gcc-13 13 --slave /usr/bin/g++ g++ /usr/bin/g++-13
update-alternatives --install /usr/bin/gcc gcc /usr/bin/gcc-14 14 --slave /usr/bin/g++ g++ /usr/bin/g++-14

update-alternatives --config gcc     # choose the default; g++ switches with it
```

You can also call a version directly without changing the default: `gcc-14`, `g++-14`.

### 3.4 Install nvm and Node.js

Prerequisites (as root):

```bash
apt update && apt install -y curl ca-certificates git
```

Install nvm **as your user** (it installs into `~/.nvm`):

```bash
su - username
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
source ~/.bashrc
command -v nvm      # prints "nvm" (it's a shell function, so `which nvm` shows nothing)
```

> Check https://github.com/nvm-sh/nvm/releases and use the latest tag if it's newer than v0.40.3.

Install and manage Node:

```bash
nvm install --lts          # latest LTS
node -v && npm -v

nvm ls-remote --lts        # list LTS versions
nvm install 22             # specific major version
nvm use 22                 # switch in the current shell
nvm alias default 22       # default for new shells
```

### 3.5 Install Python (multiple versions)

Leave the system `/usr/bin/python3` alone, because apt depends on it.

#### Option A: uv (recommended)

uv downloads prebuilt Python builds, so installs are fast and need no compilers. As your user:

```bash
curl -LsSf https://astral.sh/uv/install.sh | sh
source ~/.bashrc

uv python install 3.12 3.13 3.14   # install several versions
uv python list                     # installed and available versions
```

Using a version:

```bash
uv run --python 3.12 python --version   # run with a given version
uv venv --python 3.13                   # create .venv with 3.13
uv python pin 3.12                      # pin version for the project (.python-version)
uv python install 3.13 --default        # add python/python3 to PATH (may be preview)
```

#### Option B: pyenv (works like nvm)

pyenv compiles each version from source. Build dependencies (as root):

```bash
apt update && apt install -y build-essential curl git libssl-dev zlib1g-dev \
  libbz2-dev libreadline-dev libsqlite3-dev libncursesw5-dev xz-utils tk-dev \
  libxml2-dev libxmlsec1-dev libffi-dev liblzma-dev
```

Install (as your user):

```bash
curl https://pyenv.run | bash
cat >> ~/.bashrc <<'EOF'
export PYENV_ROOT="$HOME/.pyenv"
export PATH="$PYENV_ROOT/bin:$PATH"
eval "$(pyenv init - bash)"
EOF
source ~/.bashrc

pyenv install 3.12
pyenv install 3.13
pyenv global 3.13      # default version
pyenv local 3.12       # per-directory override
pyenv versions         # list installed versions
```

#### uv vs pyenv

| | uv | pyenv |
|---|---|---|
| Install speed | Seconds (prebuilt) | Minutes per version (compiles) |
| Build dependencies | None | Many |
| Manages venvs and packages | Yes | No (needs pyenv-virtualenv) |
| Workflow like nvm | Somewhat | Very |

### 3.6 Check the setup and clean up

As your user:

```bash
java -version
gcc --version && g++ --version
node -v && npm -v
uv python list        # or: pyenv versions
```

As root, shrink the image before backing it up:

```bash
apt clean && rm -rf /var/lib/apt/lists/*
exit                  # leave the container
```

---

## 4. Back up the container  [host]

### 4.1 Save it as an image (docker commit)

Stop the container first so files aren't changing during the backup:

```bash
docker stop devbox-base
docker commit -m "Base setup: user, Java 21, GCC/G++, nvm/Node, Python" devbox-base devbox-backup:v1
docker images devbox-backup
```

Use a new tag (`v2`, `v3`, ...) for each later backup, so older ones stay available.

### 4.2 Export it to a file (for safekeeping or another machine)

```bash
docker save devbox-backup:v1 | gzip > devbox-backup-v1.tar.gz
ls -lh devbox-backup-v1.tar.gz
```

### 4.3 Restore from the file

```bash
gunzip -c devbox-backup-v1.tar.gz | docker load
docker images devbox-backup
```

> **What a backup does and doesn't include**
> - `docker commit` saves the container's files (installed software, users, home directories).
> - It does **not** save data in mounted volumes (`-v`), running processes, or the memory limit.
>   The limit is set when each clone is created (section 5).
> - An image built for ARM64 only runs on ARM64 hosts (or slowly under emulation elsewhere).

---

## 5. Clone the backup into containers host001 ... host011  [host]

### 5.1 One container by hand

```bash
docker run -dit \
  --name host001 --hostname host001 \
  --memory 1g --memory-swap 1g \
  --restart unless-stopped \
  devbox-backup:v1 bash
```

| Flag | Meaning |
|---|---|
| `--memory 1g` | Hard RAM limit of 1 GB |
| `--memory-swap 1g` | RAM + swap total is 1 GB, so no extra swap |
| `--restart unless-stopped` | Starts again after Docker restarts, unless you stopped it |

If a process inside goes over 1 GB, the kernel kills it (out-of-memory).

### 5.2 All 11 containers with the script

Save `clone-containers.sh` next to this guide, then:

```bash
chmod +x clone-containers.sh
./clone-containers.sh              # creates host001 ... host011, 1 GB RAM each
./clone-containers.sh status       # name, state, memory limit, image
```

Other actions and settings:

```bash
./clone-containers.sh stop
./clone-containers.sh start
./clone-containers.sh remove                     # asks for confirmation
FORCE=1 ./clone-containers.sh remove             # no prompt

IMAGE=devbox-backup:v2 ./clone-containers.sh     # clone from another backup
COUNT=20 MEMORY=2g ./clone-containers.sh         # host001 ... host020, 2 GB each
PREFIX=dev- ./clone-containers.sh                # dev-001 ... dev-011 instead
```

The script skips containers that already exist, so it is safe to run again.

### 5.3 Use a clone

```bash
docker exec -it -u username host001 bash     # shell as your user
docker exec -it host001 bash                 # shell as root
```

Check memory limits and live usage:

```bash
docker stats --no-stream $(docker ps --format '{{.Names}}' --filter name=^host)
```

### 5.4 Docker Desktop memory

The 1 GB limits are caps, not reservations: idle containers use far less. Docker Desktop still runs
everything inside one VM, so if all 11 may be busy at once, raise its memory in
**Docker Desktop → Settings → Resources** (e.g. 12 GB or more), or containers will compete for RAM.

---

## 6. Alternative: build the image from a Dockerfile

Instead of setting up by hand and committing (sections 2–4), you can describe the setup in a
Dockerfile. The result can be rebuilt at any time and is easy to version.

```dockerfile
FROM ubuntu:24.04

ARG USERNAME=username
ARG NVM_VERSION=v0.40.3

# System packages: sudo, Java, GCC/G++/make, tools for nvm/uv
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        sudo curl ca-certificates git openjdk-21-jdk-headless build-essential && \
    rm -rf /var/lib/apt/lists/*

# Java (path is for ARM64; use java-21-openjdk-amd64 on x86)
ENV JAVA_HOME=/usr/lib/jvm/java-21-openjdk-arm64

# User with sudo (passwordless; fine for dev containers, not production)
RUN useradd -m -s /bin/bash ${USERNAME} && \
    usermod -aG sudo ${USERNAME} && \
    echo "${USERNAME} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${USERNAME}

USER ${USERNAME}
WORKDIR /home/${USERNAME}

# nvm + Node LTS
ENV NVM_DIR=/home/${USERNAME}/.nvm
RUN curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VERSION}/install.sh | bash && \
    . "$NVM_DIR/nvm.sh" && nvm install --lts && nvm alias default 'lts/*'

# uv + multiple Pythons
ENV PATH="/home/${USERNAME}/.local/bin:${PATH}"
RUN curl -LsSf https://astral.sh/uv/install.sh | sh && \
    uv python install 3.12 3.13

CMD ["bash", "-l"]
```

Build it with the same tag the clone script uses:

```bash
docker build -t devbox-backup:v1 .
./clone-containers.sh
```

`RUN` steps use a non-interactive shell that doesn't read `.bashrc`, which is why nvm is loaded
explicitly with `. "$NVM_DIR/nvm.sh"`.

---

## 7. Quick reference

| Step | Command |
|---|---|
| Pull image | `docker pull --platform linux/arm64 ubuntu:24.04` |
| Create base container | `docker run -dit --name devbox-base --hostname devbox-base ubuntu:24.04 bash` |
| Enter it | `docker exec -it devbox-base bash` |
| Back up as image | `docker stop devbox-base && docker commit devbox-base devbox-backup:v1` |
| Export to file | `docker save devbox-backup:v1 \| gzip > devbox-backup-v1.tar.gz` |
| Restore from file | `gunzip -c devbox-backup-v1.tar.gz \| docker load` |
| Create host001–host011 | `./clone-containers.sh` |
| Status | `./clone-containers.sh status` |
| Enter a clone | `docker exec -it -u username host001 bash` |
| Remove clones | `./clone-containers.sh remove` |

---

## License

Copyright (C) 2026 Abhishek Mishra <abhishekdoo@gmail.com>

This guide and `clone-containers.sh` are free software: you can redistribute them and/or modify
them under the terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later version.

They are distributed in the hope that they will be useful, but WITHOUT ANY WARRANTY; without
even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
[LICENSE](LICENSE) file or <https://www.gnu.org/licenses/gpl-3.0.html> for details.
