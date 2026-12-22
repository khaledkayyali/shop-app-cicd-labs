# Lab 43: Desired state

**Session 15 · 35 minutes · GitHub Codespaces**

**Goal:** stop starting Pods by hand. Tell Kubernetes "I want three copies of shop-web" with a **Deployment**, then try to break that wish: delete Pods, take a node away, release a bad version. Watch the cluster put things back every time, and roll back a release with one command.

**Words you will need:** Deployment · ReplicaSet · replicas · selector · self-healing · scale · cordon · drain · rolling update · rollout · rollback

Start from the end of Lab 42: the `shop` cluster is running and `kubectl get pods` shows no shop-web Pods.

## Step 1: Ask for three copies (7 minutes)

Create `k8s/deployment.yaml` (your Docker Hub name in the image):

```yaml
# Lab 43: three copies of shop-web, kept alive by a Deployment.
apiVersion: apps/v1
kind: Deployment
metadata:
  name: shop-web
  labels:
    app: shop-web
    part-of: shop-app
spec:
  replicas: 3
  selector:
    matchLabels:
      app: shop-web        # the Pods this Deployment owns...
  template:
    metadata:
      labels:
        app: shop-web      # ...must carry this label
        part-of: shop-app
    spec:
      containers:
        - name: web
          image: <dockerhub-user>/shop-web:3.1
          ports:
            - containerPort: 8000
          env:
            - name: STORE_NAME
              value: "Shop App on Kubernetes"
```

The `template` is the Pod from Lab 42, inside a wrapper that says how many and which ones (`selector`).

```bash
kubectl apply -f k8s/deployment.yaml
kubectl get deployments
kubectl get replicasets
kubectl get pods -o wide
```

Expected: `shop-web 3/3`, one ReplicaSet `shop-web-<hash>`, three Pods `shop-web-<hash>-<id>`, spread over `shop-worker` and `shop-worker2` (never on the control plane).

The chain of command: you → **Deployment** (what version) → **ReplicaSet** (how many) → **Pods**.

## Step 2: Self-healing (6 minutes)

Open a second terminal and watch the Pods live:

```bash
kubectl get pods -w
```

In the first terminal, delete one Pod (copy a name from the list):

```bash
kubectl delete pod <one-shop-web-pod-name>
```

In the watch, the old Pod goes `Terminating` and a **new** Pod with a new name is `Running` within seconds. Ask why:

```bash
kubectl describe replicaset -l app=shop-web | tail -6
```

The events say `Created pod: shop-web-…`. Stop the watch with **Ctrl+C**.

**Question 117:** after you deleted a Pod, what came back, with what name, and which component noticed and acted? Compare it with deleting the lone Pod in Lab 42.

## Step 3: Scale (4 minutes)

```bash
kubectl scale deployment shop-web --replicas=5
kubectl get pods -o wide
kubectl scale deployment shop-web --replicas=3
kubectl get pods
```

Five Pods in seconds, then back to three. Remember Session 7: the Auto Scaling group needed minutes to boot an EC2 server.

`kubectl scale` changed the cluster, but `k8s/deployment.yaml` still says 3. The file is the truth you keep in Git; with `kubectl apply -f` it wins again.

## Step 4: Lose a node (8 minutes)

A worker needs maintenance. First see which Pods run where:

```bash
kubectl get pods -o wide
```

Then take `shop-worker2` out of service:

```bash
kubectl drain shop-worker2 --ignore-daemonsets
kubectl get nodes
kubectl get pods -o wide
```

- `drain` first **cordons** the node (`SchedulingDisabled`: no new Pods there), then evicts its Pods.
- The ReplicaSet notices fewer than 3 Pods and creates new ones; the scheduler can only use `shop-worker`.
- `--ignore-daemonsets` leaves `kube-proxy` and `kindnet` alone: they belong on every node.

All three shop-web Pods now run on `shop-worker`. Bring the node back:

```bash
kubectl uncordon shop-worker2
kubectl get nodes
```

The Pods stay where they are; only **new** Pods may go to `shop-worker2` again.

**Question 118:** where did the Pods from `shop-worker2` go, and why could they not go to the control plane? What is the difference between `cordon` and `drain`?

## Step 5: A rolling update and a rollback (8 minutes)

Change something in the Pod template. A new setting is enough:

```bash
kubectl set env deployment/shop-web STORE_NAME="Shop App, now rolling"
kubectl rollout status deployment/shop-web
kubectl get replicasets
```

A **new** ReplicaSet appears and grows to 3 while the old one shrinks to 0, a few Pods at a time: a rolling update, the strategy from Session 14, done by Kubernetes.

Now release a version that does not exist, as a careless colleague might:

```bash
kubectl set image deployment/shop-web web=<dockerhub-user>/shop-web:9.9
kubectl get pods
kubectl rollout status deployment/shop-web --timeout=20s
```

One new Pod is stuck in `ImagePullBackOff`, and all three old Pods are **still running**: with 3 replicas, Kubernetes may add one extra Pod during a rollout but never take a working one away first, so it waits instead of killing the working version. `kubectl get pods` shows three `Running` Pods next to the broken one.

Roll back:

```bash
kubectl rollout history deployment/shop-web
kubectl rollout undo deployment/shop-web
kubectl rollout status deployment/shop-web
kubectl get pods
```

Three healthy Pods again. Open one to be sure:

```bash
kubectl port-forward deployment/shop-web 8000:8000
```

Port 8000 shows "Shop App, now rolling", version 3.1. Stop with **Ctrl+C**.

**Question 119:** during the bad release, why did the shop keep working? What did `rollout undo` go back to, and how does it compare with the blue/green rollback from Session 14?

## Step 6: Save, then stop (2 minutes)

```bash
git add k8s/deployment.yaml
git commit -m "shop-web Deployment with three replicas"
git push
kind delete cluster --name shop
docker ps
```

The cluster is gone, and that is fine: `kind create cluster --config k8s/kind-config.yaml` makes a new one in about a minute, and your YAML files rebuild everything. Stop your codespace.

## Common problems

| Message | What to do |
|---|---|
| `The Deployment "shop-web" is invalid: … selector does not match template labels` | `matchLabels` and the template's `labels` must agree |
| `error: cannot delete Pods with local storage` on drain | add `--delete-emptydir-data` (not needed with this lab's Pods) |
| `error: unable to find container named "web"` on set image | the container is named `web` in the YAML: check with `kubectl get deploy shop-web -o jsonpath='{.spec.template.spec.containers[*].name}'` |
| rollout status waits forever | that is the point in the bad release: use `--timeout=20s`, then `rollout undo` |
| all Pods on one worker after uncordon | expected: Kubernetes does not move running Pods back |

## Done when

Three shop-web Pods healed themselves, survived a drained node, went through a rolling update, a failed release and a rollback, and you can answer Questions 117 to 119.

## Submit in Google Classroom

Your answers to Questions 117 to 119 and the output of `kubectl rollout history deployment/shop-web`.

---

Previous: [Lab 42](lab-42-shop-web-in-a-pod.md) · Next: [Homework 15](homework-15.md) · [All labs](../README.md)
