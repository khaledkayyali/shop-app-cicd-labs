# Lab 46: One door, many services

**Session 16 · 35 minutes · GitHub Codespaces**

**Goal:** route by path and by host name with Ingress rules, the way your nginx gateway did in Session 14. Then break the path to the shop in three places and learn to read what `404`, `502` and `503` tell you.

**Words you will need:** path rule · host rule · `pathType` · backend · `404` / `502` / `503` · endpoints · debugging from the inside out

Start from the end of Lab 45: Traefik runs, and `curl localhost:8080` shows the shop.

## Step 1: Route by path (8 minutes)

In Session 14 your `proxy/nginx.conf` said: `/api/reviews` goes to `reviews`, everything else goes to `web`. Write the same two rules as an Ingress. Replace `k8s/ingress.yaml`:

```yaml
# Lab 46: one door, two services. The same rules as proxy/nginx.conf in Session 14.
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: shop
  namespace: shop
  labels:
    part-of: shop-app
spec:
  ingressClassName: traefik
  rules:
    - http:
        paths:
          - path: /api/reviews
            pathType: Prefix
            backend:
              service:
                name: reviews
                port:
                  number: 8001
          - path: /
            pathType: Prefix
            backend:
              service:
                name: shop-web
                port:
                  number: 80
```

```bash
kubectl apply -f k8s/ingress.yaml
kubectl describe ingress shop
```

Use both services through the one door:

```bash
curl -s localhost:8080/api/reviews
curl -s -X POST localhost:8080/api/reviews \
  -H "Content-Type: application/json" \
  -d '{"product": "Coffee mug", "stars": 4, "text": "Through the Ingress"}'
curl -s localhost:8080/api/reviews
```

Refresh the shop on port 8080: your review is there.

`pathType: Prefix` matches the path and everything below it. `Exact` would match only that one path. When two rules match, the longer path wins, as in nginx.

## Step 2: Route by host name (7 minutes)

One gateway can also serve many domains. Create `k8s/ingress-reviews-host.yaml`:

```yaml
# Lab 46: routing by host name. A second Ingress, the same controller, the same door.
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: reviews-host
  namespace: shop
  labels:
    part-of: shop-app
spec:
  ingressClassName: traefik
  rules:
    - host: reviews.shop.local
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: reviews
                port:
                  number: 8001
```

```bash
kubectl apply -f k8s/ingress-reviews-host.yaml
kubectl get ingress
```

We do not own a real domain, so we send the name ourselves in the `Host` header, exactly as a browser does:

```bash
curl -s localhost:8080/health
curl -s -H "Host: reviews.shop.local" localhost:8080/health
```

```text
{"status":"ok","version":"3.1"}
{"service":"reviews","status":"ok"}
```

The same address, port and path, and two different services answered.

**Question 126:** which service answers each of these, and which rule decided it? (a) `localhost:8080/` (b) `localhost:8080/api/reviews` (c) `localhost:8080/api` (d) `localhost:8080/health` with `Host: reviews.shop.local`

## Step 3: Break it in three places (12 minutes)

A request passes four stations: **Ingress → Service → endpoints → Pod**. Break one at a time. After each break: run `curl`, look at the station, then repair it.

**Break A: the Service finds no Pods.**

```bash
kubectl patch service shop-web -p '{"spec":{"selector":{"app":"shop-wbe"}}}'
curl -s -w ' HTTP %{http_code}\n' localhost:8080
kubectl get endpointslices -l kubernetes.io/service-name=shop-web
kubectl get pods -l app=shop-web
```

`no available server` and `HTTP 503`. The Pods are `Running`, but the endpoint list is empty. Repair it:

```bash
kubectl apply -f k8s/web-service.yaml
curl -s -o /dev/null -w 'HTTP %{http_code}\n' localhost:8080
```

**Break B: the Service sends to the wrong port.**

```bash
kubectl patch service shop-web --type=json \
  -p '[{"op":"replace","path":"/spec/ports/0/targetPort","value":8080}]'
curl -s -w ' HTTP %{http_code}\n' localhost:8080
kubectl get endpointslices -l kubernetes.io/service-name=shop-web
```

`Bad Gateway` and `HTTP 502`. The endpoints are there, but the PORTS column says `8080`, and gunicorn listens on `8000`. Repair it with `kubectl apply -f k8s/web-service.yaml`.

**Break C: the Ingress names a Service that does not exist.**

```bash
sed 's/name: reviews$/name: reviewz/' k8s/ingress.yaml | kubectl apply -f -
curl -s -o /dev/null -w 'HTTP %{http_code}\n' localhost:8080/api/reviews
kubectl describe ingress shop
kubectl logs -n traefik deployment/traefik | tail -3
```

`HTTP 404`. `describe` says `<error: services "reviewz" not found>`, and Traefik's log says `Cannot create service` with `service not found`. Traefik leaves that rule out, so the request falls to the `/` rule, and shop-web has no such page. Repair it with `kubectl apply -f k8s/ingress.yaml`.

| You see | Meaning | Look at |
|---|---|---|
| `404` | no rule matched, or the rule was left out | `kubectl describe ingress` |
| `503` | a rule matched, but the Service has no Pods | `kubectl get endpointslices` |
| `502` | there are Pods, but they do not answer on that port | `targetPort`, `kubectl logs` |

**Question 127:** a colleague writes "the site gives 503, but all Pods are Running". Which command do you run first, what do you expect to see, and what are two possible causes?

## Step 4: A release with a customer watching (6 minutes)

Your `watch.sh` from Session 14 asks `localhost:8080` five times a second, and that is the gateway now. Start it in a second terminal (`./watch.sh`), then restart all shop-web Pods one by one:

```bash
kubectl rollout restart deployment/shop-web
kubectl rollout status deployment/shop-web
```

Write down how much `failed=` went up. It may be 0 or a few. Compare it with `docker compose restart` in Lab 39. If some failed: Kubernetes sent requests to a new Pod as soon as its container **started**, a moment before gunicorn was **ready**. Session 20 closes that gap with a *readiness probe*. Stop `watch.sh` with **Ctrl+C**.

**Question 128:** compare Lab 38 and 39 with today: which object replaced (a) the `location` blocks, (b) `server web-blue:8000` in the `upstream`, (c) `nginx -s reload`? Which thing from Session 14 can you **not** write with today's Ingress rules?

## Step 5: Save, then stop (2 minutes)

```bash
git add k8s/ingress.yaml k8s/ingress-reviews-host.yaml
git commit -m "Ingress rules by path and by host"
git push
kind delete cluster --name shop
```

Then stop your codespace. Homework 16 starts by rebuilding everything from your files.

## Common problems

| Message | What to do |
|---|---|
| `405 Method Not Allowed` on the POST | the request went to shop-web: the `/api/reviews` rule is missing or has a typo |
| break A or B still active after the repair | you repaired another file: `kubectl get service shop-web -o yaml` and compare with `k8s/web-service.yaml` |
| the host rule does not answer | the header must be exactly `Host: reviews.shop.local`, without `http://` and without a port |
| `watch.sh: No such file or directory` | it is in the repository root since Lab 39: `git pull`, or copy it from there |

## Done when

Two rules by path and one by host work through port 8080, you caused and repaired a 404, a 502 and a 503, and you can answer Questions 126 to 128.

## Submit in Google Classroom

Your answers to Questions 126 to 128, and for each break: the status code and the command that showed you the cause.

---

Previous: [Lab 45](lab-45-doors-into-the-cluster.md) · Next: [Homework 16](homework-16.md) · [All labs](../README.md)
