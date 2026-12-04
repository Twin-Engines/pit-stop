# Tutorial: the `twin` cluster

`twin` is a Kubernetes cluster with three nodes (one server, two agents), built with
[k3d](https://k3d.io), which runs k3s nodes as Docker containers. Everything in Pit Stop runs on it.

There are two roles:

- **PC**: the Windows PC that runs the cluster, inside WSL2 (Ubuntu).
- **Laptops**: both MacBooks, which manage the cluster remotely with `kubectl` over Tailscale.

Do it in this order: **Part 1** on the PC, then **Part 2** on **each** laptop, then **Part 3** to check everything.

| Script | Where | What it does |
|---|---|---|
| `cluster/k3d/setup-host.sh` | PC | Turns on automatic security updates (once) |
| `cluster/k3d/cluster.sh` | PC | Creates, deletes, recreates the cluster; prints its kubeconfig |
| `cluster/k3d/measure-idle.sh` | PC | Measures idle CPU and memory |
| `cluster/k3d/fetch-kubeconfig.sh` | laptop | Copies the kubeconfig from the PC |

---

## Part 1: PC (inside WSL2 Ubuntu)

Every command in this part runs in the Ubuntu terminal of WSL2, not in Windows PowerShell.

### 1. Turn on systemd (once)

Automatic updates and the SSH server need systemd. Add this to `/etc/wsl.conf`
(`sudo nano /etc/wsl.conf`):

```ini
[boot]
systemd=true
```

Then in **Windows PowerShell** run `wsl --shutdown` and open Ubuntu again.
Check: `ps -p 1 -o comm=` prints `systemd`.

### 2. Install the tools (once)

```bash
sudo apt update && sudo apt install -y git python3 curl openssh-server

# Docker
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER          # then close Ubuntu and open it again

# k3d and kubectl
curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
sudo snap install kubectl --classic

# Tailscale (inside WSL2, so WSL2 gets its own Tailscale name and IP)
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
```

Check that everything works:

```bash
docker run --rm hello-world
k3d version
kubectl version --client
tailscale status
```

### 3. Turn on SSH, so the laptops can connect (once)

```bash
sudo systemctl enable --now ssh
whoami                     # your Ubuntu user name
tailscale status | head -1 # the first line shows this PC's Tailscale IP and name
```

Send the **user name** and the **Tailscale name** to whoever sets up a laptop. Part 2 calls
them `<user>` and `<pc-name>`.

### 4. Download the code (once)

```bash
git clone https://github.com/Twin-Engines/pit-stop.git ~/pit-stop
cd ~/pit-stop
```

Until the pull request is merged into `main`, also run `git checkout twin-13-k3d-cluster`.
To get the latest version later: `cd ~/pit-stop && git pull`.

### 5. Turn on security updates (once)

```bash
sudo ./cluster/k3d/setup-host.sh
```

### 6. Create the cluster

```bash
./cluster/k3d/cluster.sh create
```

It takes under 3 minutes and ends with `cluster 'twin' ready in …s` and a list of three nodes.
**Write down the time**: Part 3 needs it.

### Everyday commands

```bash
./cluster/k3d/cluster.sh status       # are the 3 nodes Ready?
./cluster/k3d/cluster.sh delete       # remove the cluster
./cluster/k3d/cluster.sh recreate     # remove and build again from scratch
./cluster/k3d/measure-idle.sh         # idle CPU/memory table
```

After `recreate`, each laptop must fetch the kubeconfig again (Part 2, step 4).

---

## Part 2: Each laptop (do it on both MacBooks)

You need `<user>` and `<pc-name>` from Part 1, step 3.

### 1. Install kubectl and Tailscale (once)

```bash
brew install kubectl
brew install --cask tailscale
```

Open Tailscale and log in to the **same tailnet** as the PC. Check that the PC is in the list:

```bash
tailscale status
```

(`kubectl` may already be installed with Docker Desktop: `kubectl version --client`.)

### 2. Let the laptop log in to the PC with SSH (once)

```bash
ls ~/.ssh/id_ed25519.pub || ssh-keygen -t ed25519     # create a key if you have none
ssh-copy-id <user>@<pc-name>                          # asks for the Ubuntu password once
ssh <user>@<pc-name> echo ok                          # must print "ok" with no password
```

### 3. Download the code (once)

```bash
git clone https://github.com/Twin-Engines/pit-stop.git ~/Developer/TwinEngine/pit-stop
cd ~/Developer/TwinEngine/pit-stop
```

(Skip this if you have it already; run `git pull` instead.)

### 4. Get access to the cluster

```bash
./cluster/k3d/fetch-kubeconfig.sh <user>@<pc-name>
```

It saves `~/.kube/twin.yaml` and prints the three nodes. To use it in every terminal,
add this line to `~/.zshrc` and open a new terminal:

```bash
export KUBECONFIG=~/.kube/twin.yaml
```

The kubeconfig gives full access to the cluster: never commit it or share it.

---

## Part 3: Check that everything works

Each line is one acceptance criterion of TWIN-13. Tick it when it passes.

| # | Where | Run | Passes when |
|---|---|---|---|
| 1 | PC | `./cluster/k3d/cluster.sh create` | It ends with `ready in …s` under 180 s |
| 2 | Laptop 1 | `kubectl get nodes` | 3 nodes, all `Ready`, no certificate error |
| 3 | Laptop 2 | `kubectl get nodes` | 3 nodes, all `Ready`, no certificate error |
| 4 | Laptop | the certificate command below | It lists the PC's Tailscale name and IP |
| 5 | PC | `./cluster/k3d/cluster.sh recreate` | It finishes with no manual step; then step 4 of Part 2 on a laptop works again |
| 6 | PC | `systemctl is-active unattended-upgrades` and `apt-config dump \| grep Periodic` | `active`, and `Update-Package-Lists "1"` and `Unattended-Upgrade "1"` |
| 7 | PC | `./cluster/k3d/measure-idle.sh`, 5 minutes after `create` | Paste its output in [Idle usage](#idle-usage) below |

Certificate command (check 4), on a laptop:

```bash
openssl s_client -connect <pc-name>:6443 </dev/null 2>/dev/null \
  | openssl x509 -noout -ext subjectAltName
```

---

## Try it without the PC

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
| `warning: systemd is not running` | Turn on systemd (Part 1, step 1) |
| `ssh: Could not resolve hostname` | Tailscale is off on the laptop or the PC; check `tailscale status` on both |
| `Connection refused` on SSH | On the PC: `sudo systemctl enable --now ssh` |
| `ssh` asks for a password every time | Run `ssh-copy-id` again (Part 2, step 2) |
| `did not receive a valid kubeconfig` | The cluster is not running, or the repo is not at `~/pit-stop` on the PC (set `PIT_STOP_DIR`) |
| Certificate error in `kubectl` | The cluster was recreated: run Part 2, step 4 again |
| `kubectl` times out | The PC is asleep or WSL2 is closed: open Ubuntu on the PC |

## Idle usage

Output of `./cluster/k3d/measure-idle.sh`, five minutes after `create`, with nothing deployed:

_To be filled in._
