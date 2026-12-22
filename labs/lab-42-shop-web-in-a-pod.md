# Lab 42: shop-web in a Pod

**Session 15 · 40 minutes · GitHub Codespaces**

**Goal:** run shop-app's web image on Kubernetes as a **Pod**, first with one command, then from a YAML file. Find out which node it landed on, read its logs, step inside it, open its page, break it on purpose, and see that a lone Pod does not come back.

**Words you will need:** Pod · manifest · `apiVersion` / `kind` / `metadata` / `spec` · label · imperative · declarative · `kubectl apply` · events · port-forward · ImagePullBackOff

Start from the end of Lab 41: the `shop` cluster is running (`kubectl get nodes`).

## Step 1: Put shop-web where the cluster can find it (7 minutes)

Kubernetes nodes pull images from a registry, like the EC2 server did in Session 12. Build version 3.1 of shop-web (the Session 14 `web.py` with the free-delivery tagline) under **your** Docker Hub name and push it:

```bash
docker login -u <dockerhub-user>
docker build --build-arg APP_VERSION=3.1 -t <dockerhub-user>/shop-web:3.1 .
docker push <dockerhub-user>/shop-web:3.1
```

Expected end: `3.1: digest: sha256:… size: …`. On hub.docker.com, check that the `shop-web` repository is **Public** (Settings → Visibility), or the nodes cannot pull it.

If you still have `shop-web:3.1` from Session 14, you can tag it instead of building: `docker tag shop-web:3.1 <dockerhub-user>/shop-web:3.1`.

## Step 2: One command, one Pod (6 minutes)

The quick, **imperative** way:

```bash
kubectl run hello --image=nginx:1.27-alpine --port=80
kubectl get pods -o wide
```

Run `get pods` again until the STATUS goes from `ContainerCreating` to `Running`. The NODE column says which worker the scheduler chose. Note the Pod's IP too.

```bash
kubectl describe pod hello
```

Read the **Events** at the bottom, in order: `Scheduled` (the scheduler picked a node), `Pulling`, `Pulled`, `Created`, `Started` (the kubelet on that node did the rest).

```bash
kubectl delete pod hello
```

## Step 3: The same, as a file (7 minutes)

The **declarative** way: write what you want, let Kubernetes make it so. Create `k8s/pod.yaml` (put your Docker Hub name in the image):

```yaml
# Lab 42: shop-web as a single Pod.
apiVersion: v1
kind: Pod
metadata:
  name: shop-web
  labels:
    app: shop-web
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

Every Kubernetes manifest has the same four parts: `apiVersion` (which version of the API), `kind` (what it is), `metadata` (name and **labels**, the sticky notes Kubernetes uses to find things), and `spec` (what you want).

```bash
kubectl apply -f k8s/pod.yaml
kubectl get pods -o wide --show-labels
kubectl get pods -l app=shop-web
```

`-l app=shop-web` finds Pods by label. You will use this a lot: Deployments and Services find their Pods exactly this way.

## Step 4: Look inside (8 minutes)

```bash
kubectl logs shop-web
kubectl exec -it shop-web -- sh
```

Inside the Pod:

```sh
hostname
whoami
env | grep -E "STORE_NAME|KUBERNETES_SERVICE"
python -c "import urllib.request as u; print(u.urlopen('http://localhost:8000/health').read().decode())"
exit
```

`hostname` is the Pod's name; `whoami` says `app` (the non-root user from Session 13); Kubernetes added `KUBERNETES_SERVICE_HOST` by itself; the app answers on port 8000 inside the Pod (the slim image has no curl or wget, so we ask with Python).

Now open the page from your codespace:

```bash
kubectl port-forward pod/shop-web 8000:8000
```

Open port **8000** in the **PORTS** tab: "Welcome to Shop App on Kubernetes", "Free delivery on orders over 200 ILS.", version 3.1, *No database configured*, *Reviews are not available right now*. The Session 14 timeout pays off: the app runs fine alone. Stop the port-forward with **Ctrl+C**.

**Question 116:** `hostname` printed the Pod's name. Why can you not open the Pod's IP (from `get pods -o wide`) directly from your codespace, and what did `kubectl port-forward` do instead? How is it different from `docker run -p`?

## Step 5: Break it on purpose (6 minutes)

```bash
kubectl run broken --image=<dockerhub-user>/shop-web:9.9
kubectl get pods
```

After a few seconds: `ErrImagePull`, then `ImagePullBackOff`.

```bash
kubectl describe pod broken | tail -8
```

The events say why: `Failed to pull image … not found`, then `Back-off pulling image`. Kubernetes keeps retrying, waiting longer each time.

Fix it by changing the image of the running Pod:

```bash
kubectl set image pod/broken broken=<dockerhub-user>/shop-web:3.1
kubectl get pods
```

**Question 114:** what STATUS did you see, which line in the events explained it, and what are two different mistakes that cause it?

## Step 6: A Pod alone does not come back (6 minutes)

```bash
kubectl delete pod shop-web
kubectl get pods
```

It is gone, and nothing brings it back. Now the same with a container that crashes: Kubernetes **restarts** containers inside a Pod, but never recreates a deleted Pod.

```bash
kubectl exec broken -- sh -c 'kill 1'
kubectl get pods
```

The RESTARTS column of `broken` goes to `1`: the kubelet restarted the container. Clean up:

```bash
kubectl delete pod broken
kubectl get pods
```

**Question 115:** after `kubectl delete pod shop-web`, what happened and why? After `kill 1`, what happened and who did it? What do we need so that a deleted Pod comes back?

## Step 7: Save your work

```bash
git add k8s/pod.yaml
git commit -m "shop-web as a Kubernetes Pod"
git push
```

Keep the cluster running for Lab 43.

## Common problems

| Message | What to do |
|---|---|
| `ImagePullBackOff` on shop-web | the image name has a typo, `<dockerhub-user>` was not replaced, or the Docker Hub repository is private |
| `error: unable to upgrade connection` on exec or port-forward | the Pod is not `Running` yet: wait |
| `Unable to listen on port 8000 … address already in use` | something else uses 8000: `kubectl port-forward pod/shop-web 8010:8000` |
| `error: the server doesn't have a resource type "pod.yaml"` | you forgot `-f` in `kubectl apply -f` |

## Done when

shop-web ran as a Pod, you opened its page with port-forward, you saw and fixed `ImagePullBackOff`, and you can answer Questions 114 to 116.

## Submit in Google Classroom

Your answers to Questions 114 to 116 and the Events of `kubectl describe pod broken` from Step 5.

---

Previous: [Lab 41](lab-41-your-first-cluster.md) · Next: [Lab 43](lab-43-desired-state.md) · [All labs](../README.md)
