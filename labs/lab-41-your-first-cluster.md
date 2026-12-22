# Lab 41: Your first Kubernetes cluster

**Session 15 · 35 minutes · GitHub Codespaces**

**Goal:** build a real Kubernetes cluster with one control plane and two worker nodes inside your codespace, then look inside it: find the parts of the control plane, see what runs on every node, and follow one `kubectl` command from your terminal to the cluster's database.

**Words you will need:** cluster · node · control plane · worker · kube-apiserver · etcd · scheduler · controller manager · kubelet · kube-proxy · kubectl · kubeconfig · context · namespace

Open your codespace on `shop-app`. Nothing in this lab uses AWS. We use **kind** (Kubernetes IN Docker): each Kubernetes node is a Docker container, so a whole cluster fits in your codespace for free.

```text
 your terminal                        Docker in your codespace
 ┌──────────┐   ~/.kube/config    ┌────────────────────────────────────────────┐
 │ kubectl  │ ──── HTTPS ───────► │ shop-control-plane  (API server, etcd,     │
 └──────────┘                     │                      scheduler, controllers)│
                                  │ shop-worker         (your apps run here)    │
                                  │ shop-worker2        (your apps run here)    │
                                  └────────────────────────────────────────────┘
```

## Step 1: The tools (5 minutes)

Check whether `kubectl` (the Kubernetes command line) is already installed:

```bash
kubectl version --client
```

If you see `command not found`, install it:

```bash
curl -LO "https://dl.k8s.io/release/$(curl -Ls https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install -m 0755 kubectl /usr/local/bin/kubectl
rm kubectl
kubectl version --client
```

Install `kind`:

```bash
curl -Lo ./kind https://kind.sigs.k8s.io/dl/v0.33.0/kind-linux-amd64
chmod +x ./kind
sudo mv ./kind /usr/local/bin/kind
kind version
```

Expected: `Client Version: v1.3x.x` and `kind v0.33.0 …`.

## Step 2: Describe the cluster, then create it (8 minutes)

A cluster is described in a file, like everything else in this course. Create `k8s/kind-config.yaml` in your repository:

```yaml
# Session 15: a Kubernetes cluster named "shop" with one control plane and two workers.
# Every "node" is a Docker container in your codespace.
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: shop
nodes:
  - role: control-plane
  - role: worker
  - role: worker
```

```bash
kind create cluster --config k8s/kind-config.yaml
```

The first time takes 1 to 3 minutes (it downloads the node image). Expected end:

```text
 ✓ Ensuring node image (kindest/node:v1.3x.x) 🖼
 ✓ Preparing nodes 📦 📦 📦
 ✓ Writing configuration 📜
 ✓ Starting control-plane 🕹️
 ✓ Installing CNI 🔌
 ✓ Installing StorageClass 💾
 ✓ Joining worker nodes 🚜
Set kubectl context to "kind-shop"
```

Now look at it from two sides:

```bash
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
kubectl get nodes -o wide
```

Docker shows three containers. Kubernetes shows three nodes, `Ready`, with roles `control-plane` and `<none>` (workers), each with its own internal IP.

**Question 112:** `docker ps` shows 3 containers and `kubectl get nodes` shows 3 nodes. What is a kind "node", really? How is a node in a real company cluster (for example on AWS) different?

## Step 3: Where does kubectl send its commands? (5 minutes)

```bash
kubectl cluster-info
kubectl config get-contexts
kubectl config view --minify
```

- `cluster-info` prints the **API server** address (`https://127.0.0.1:<port>`): every command goes there.
- A **context** is a saved choice of cluster + user + namespace. kind created `kind-shop` and selected it (the `*`).
- The file behind all this is `~/.kube/config`, the **kubeconfig**. Session 18 is all about it.

Watch a command travel with more detail:

```bash
kubectl get nodes -v=6 2>&1 | grep -E "Config loaded|GET https"
```

You see kubectl load `/home/codespace/.kube/config`, then send an HTTPS `GET` to `/api/v1/nodes` with an answer `200 OK`. kubectl is only a client of a REST API.

**Question 113:** follow `kubectl get pods` from your terminal to the place where Kubernetes stores its state: which file, which component, which database? (Use the words kubeconfig, kube-apiserver and etcd.)

## Step 4: The control plane is made of Pods (7 minutes)

```bash
kubectl get namespaces
kubectl get pods -n kube-system -o wide
```

A **namespace** is a folder for objects. `kube-system` holds Kubernetes' own parts. Find these in the list, and note the NODE column:

| Pod name starts with | What it does | Runs on |
|---|---|---|
| `kube-apiserver-` | the front door: every request goes through it | control plane |
| `etcd-` | the database of the cluster's state | control plane |
| `kube-scheduler-` | picks a node for each new Pod | control plane |
| `kube-controller-manager-` | loops that make the real state match the desired state | control plane |
| `coredns-` | the cluster's DNS (Session 16) | any node |
| `kube-proxy-` | network rules for Services, one per node | every node |
| `kindnet-` | the Pod network (CNI), one per node | every node |

Look closer at two of them:

```bash
kubectl describe pod -n kube-system -l component=kube-scheduler | grep -E "^Node:|Image:"
kubectl get pods -n kube-system -l k8s-app=kube-proxy -o wide
```

The scheduler runs on `shop-control-plane`; there is one `kube-proxy` on **each** of the three nodes.

On every node there is also the **kubelet**, the node's agent. It is not a Pod: it is a normal program on the node. See it inside a worker:

```bash
docker exec shop-worker systemctl is-active kubelet containerd
```

Expected: `active` twice: the kubelet, and **containerd**, the container runtime that actually starts the containers (the same containerd you met under Docker in Session 12).

**Question 111:** name four components you found, where each runs (control plane or every node), and what each one does in one sentence.

## Step 5: Ask the cluster what it knows (5 minutes)

```bash
kubectl api-resources | head -20
kubectl explain pod.spec.containers.ports
kubectl get all -A | head -20
```

- `api-resources`: every kind of object the API knows (pods, nodes, deployments, services…), with short names like `po`, `no`, `deploy`.
- `explain`: built-in documentation for any field. In the CKAD exam this is your best friend.
- `get all -A`: objects in **all** namespaces.

## Step 6: Save the cluster file

```bash
git add k8s/kind-config.yaml
git commit -m "kind cluster for Kubernetes labs"
git push
```

Keep the cluster running for Lab 42.

## Common problems

| Message | What to do |
|---|---|
| `kind: command not found` | Step 1 again; check `ls -l /usr/local/bin/kind` |
| `failed to create cluster: node(s) already exist for a cluster with the name "shop"` | `kind delete cluster --name shop`, then create again |
| `The connection to the server localhost:8080 was refused` | no context selected: `kubectl config use-context kind-shop` |
| `ERROR: failed to create cluster … toomanyrequests` | log in to Docker Hub: `docker login -u <dockerhub-user>` |
| nodes `NotReady` for a minute | normal while the network starts; wait and run `kubectl get nodes` again |

## Done when

`kubectl get nodes` shows three `Ready` nodes, you found the control plane Pods in `kube-system`, and you can answer Questions 111 to 113.

## Submit in Google Classroom

Your answers to Questions 111 to 113 and the output of `kubectl get nodes -o wide`.

---

Previous: [Homework 14](homework-14.md) · Next: [Lab 42](lab-42-shop-web-in-a-pod.md) · [All labs](../README.md)
