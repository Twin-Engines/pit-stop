# Tutorial: the `twin` cluster

`twin` is a Kubernetes cluster with three nodes (one server, two agents), built with
[k3d](https://k3d.io), which runs k3s nodes as Docker containers. Everything in Pit Stop runs on it.

There are two roles:

- **Cluster host**: the Linux machine (or WSL2 on Windows) that runs the cluster.
- **Workstation**: any computer that manages the cluster remotely with `kubectl`.

| Script | Where | What it does |
|---|---|---|
| `cluster/k3d/setup-host.sh` | host | Turns on automatic security updates (once) |
| `cluster/k3d/cluster.sh` | host | Creates, deletes, recreates the cluster; prints its kubeconfig |
| `cluster/k3d/measure-idle.sh` | host | Measures idle CPU and memory |
| `cluster/k3d/fetch-kubeconfig.sh` | workstation | Copies the kubeconfig from the host |

---

## Part 1: Cluster host

### 1. Install the tools (once)

On Ubuntu (also inside WSL2):

```bash
sudo apt update && sudo apt install -y git python3 curl

# Docker
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER          # then log out and back in

# k3d and kubectl
curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
sudo snap install kubectl --classic

# Tailscale
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
```

**WSL2 only:** systemd must be on. Add this to `/etc/wsl.conf`, then run `wsl --shutdown` in Windows and open Ubuntu again:

```ini
[boot]
systemd=true
```

Check that everything works:

```bash
docker run --rm hello-world
k3d version
kubectl version --client
tailscale status
```

### 2. Download the code

```bash
git clone https://github.com/Twin-Engines/pit-stop.git ~/pit-stop
cd ~/pit-stop
```

To get the latest version later: `cd ~/pit-stop && git pull`.

### 3. Turn on security updates (once)

```bash
sudo ./cluster/k3d/setup-host.sh
```

### 4. Create the cluster

```bash
./cluster/k3d/cluster.sh create
```

It takes under 3 minutes and ends with `cluster 'twin' ready in …s` and a list of three nodes.

### 5. Everyday commands

```bash
./cluster/k3d/cluster.sh status       # are the 3 nodes Ready?
./cluster/k3d/cluster.sh delete       # remove the cluster
./cluster/k3d/cluster.sh recreate     # remove and build again from scratch
./cluster/k3d/measure-idle.sh         # idle CPU/memory table
```

After `recreate`, workstations must fetch the kubeconfig again (step 2 below).

---

## Part 2: Workstation

### 1. Requirements

- `kubectl` installed (macOS: `brew install kubectl`)
- Tailscale running, in the same tailnet as the host
- SSH access to the host with your key
- This repository cloned

### 2. Get access to the cluster

```bash
./cluster/k3d/fetch-kubeconfig.sh <user>@<host-tailscale-name>
export KUBECONFIG=~/.kube/twin.yaml
kubectl get nodes
```

You should see three nodes in `Ready` state. Add the `export` line to `~/.zshrc` to keep it.

The kubeconfig gives full access to the cluster: never commit it or share it.

---

## Try it without a host

On any machine with Docker, k3d and kubectl:

```bash
TWIN_TS_NAME=localhost TWIN_TS_IP=127.0.0.1 ./cluster/k3d/cluster.sh create
./cluster/k3d/cluster.sh status
./cluster/k3d/cluster.sh delete
```

## Troubleshooting

| Problem | Fix |
|---|---|
| `Permission denied` when running a script | `chmod +x cluster/k3d/*.sh` |
| `Docker is not running` | Start Docker (`sudo systemctl start docker`) |
| `cluster 'twin' already exists` | Use `recreate` |
| `could not read Tailscale IP/name` | Run `sudo tailscale up` |
| Certificate error in `kubectl` | Fetch the kubeconfig again |
| `warning: systemd is not running` | WSL2: enable systemd (Part 1, step 1) |

## Idle usage

Output of `./cluster/k3d/measure-idle.sh`, five minutes after `create`, with nothing deployed:

_To be filled in._
