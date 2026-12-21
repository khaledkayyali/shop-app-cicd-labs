# Lab 39: Release without downtime

**Session 14 · 40 minutes · GitHub Codespaces**

**Goal:** release a new version of shop-app while a "customer" keeps using the shop, and count the failed requests. First the naive way (restart the app), then **blue/green** (two versions side by side, the gateway switches), then **rollback** in one second, then a **canary** (a few users get the new version first).

**Words you will need:** release · downtime · blue/green · rollback · canary · upstream · `nginx -s reload` · YAML anchor

Start from the end of Lab 38: the four services are running (`docker compose ps`).

## Step 1: Build version 3.1 (5 minutes)

Version 3.0 is the image `shop-web:3.0` that runs now. Make a visible change: in `web.py`, change the `TAGLINE` line to

```python
TAGLINE = "Free delivery on orders over 200 ILS."
```

Build it as a **new** image, next to the old one:

```bash
docker build --build-arg APP_VERSION=3.1 -t shop-web:3.1 .
docker images shop-web
```

```text
REPOSITORY   TAG   IMAGE ID       CREATED          SIZE
shop-web     3.1   9c1e…          5 seconds ago    …
shop-web     3.0   4b2d…          20 minutes ago   …
```

Two versions, both ready. Nothing changed for the customers yet.

## Step 2: Two colours (8 minutes)

Replace `compose.yaml`. The single `web` service becomes **two**: `web-blue` runs 3.0, `web-green` runs 3.1. Their shared settings are written once (`x-web: &web`) and reused with `<<: *web`.

```yaml
# Session 14, Lab 39: blue/green. Two versions of web run side by side;
# the gateway decides which one gets the users (see proxy/nginx.conf).

# Settings that web-blue and web-green share (a YAML anchor: written once, used twice)
x-web: &web
  expose:
    - "8000"
  environment: &web-env
    STORE_NAME: ${STORE_NAME}
    DB_HOST: db
    DB_NAME: ${DB_NAME}
    DB_USER: ${DB_USER}
    DB_PASSWORD: ${DB_PASSWORD}
    REVIEWS_URL: http://reviews:8001
  depends_on:
    db:
      condition: service_healthy
  restart: unless-stopped

services:
  proxy:
    image: nginx:1.27-alpine
    ports:
      - "8080:80"
    volumes:
      - ./proxy:/etc/nginx/conf.d:ro
    depends_on:
      - web-blue
      - web-green
      - reviews
    restart: unless-stopped

  web-blue:
    <<: *web
    image: shop-web:3.0

  web-green:
    <<: *web
    image: shop-web:3.1

  reviews:
    build: ./reviews
    image: shop-reviews:1.0
    expose:
      - "8001"
    volumes:
      - reviewsdata:/data
    restart: unless-stopped

  db:
    image: mysql:8.4
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASSWORD}
      MYSQL_DATABASE: ${DB_NAME}
      MYSQL_USER: ${DB_USER}
      MYSQL_PASSWORD: ${DB_PASSWORD}
    volumes:
      - dbdata:/var/lib/mysql
      - ./db/init.sql:/docker-entrypoint-initdb.d/init.sql:ro
    healthcheck:
      test: ["CMD-SHELL", "mysqladmin ping -h 127.0.0.1 -u root -p$$MYSQL_ROOT_PASSWORD --silent"]
      interval: 5s
      timeout: 5s
      retries: 20
      start_period: 30s
    restart: unless-stopped

volumes:
  dbdata:
  reviewsdata:
```

Replace `proxy/nginx.conf`. The `upstream shop` block is the list of app servers the gateway may use. The `#` decides which colour is live:

```nginx
# Lab 39: the gateway sends users to ONE colour. To release:
#   1. move the "#" so the other colour is live
#   2. docker compose exec proxy nginx -s reload
upstream shop {
    server web-blue:8000;      # live
    # server web-green:8000;   # idle
}

server {
    listen 80;

    location /api/reviews {
        proxy_pass http://reviews:8001;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }

    location / {
        proxy_pass http://shop;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
```

```bash
docker compose up -d --remove-orphans
docker compose exec proxy nginx -s reload
docker compose ps
```

The `reload` makes sure nginx reads the new file (Step 5 explains it). You see `web-blue` and `web-green` (and no more `web`). The page on port 8080 still says `version 3.0` and "Fast delivery to every city.": blue is live, green waits.

Check that green works **before** any customer sees it:

```bash
docker compose exec proxy wget -qO- http://web-green:8000/health
```

```text
{"status":"ok","version":"3.1"}
```

## Step 3: A customer that never stops (3 minutes)

Create `watch.sh` in the repository folder:

```bash
#!/bin/bash
# Session 14: plays a customer. Asks the shop 5 times a second and counts failed requests.
# Run it in a second terminal: ./watch.sh   (stop with Ctrl+C)
ok=0
failed=0
while true; do
  code=$(curl -s -o /tmp/shop-page.html -w '%{http_code}' --max-time 2 http://localhost:8080/)
  version=$(grep -o 'version [0-9.a-z]*' /tmp/shop-page.html 2>/dev/null | head -1)
  if [ "$code" = "200" ]; then ok=$((ok + 1)); else failed=$((failed + 1)); fi
  echo "$(date +%T)  HTTP $code  ${version:-no page}   ok=$ok  failed=$failed"
  sleep 0.2
done
```

```bash
chmod +x watch.sh
```

Open a **second terminal** (the **+** button in the terminal panel, or the split icon), and run it there:

```bash
./watch.sh
```

Every line is one request: `HTTP 200  version 3.0   ok=…  failed=0`. Keep it running for the whole lab and work in the first terminal.

## Step 4: The naive release (4 minutes)

The old way to release is to restart the app. Do it to blue (the live colour) and watch the second terminal:

```bash
docker compose restart web-blue
```

For one or two seconds the lines say `HTTP 502`: nginx had nobody to send the customer to. Write down how much `failed=` went up.

**Question 105:** how many requests failed, and why exactly? Imagine 1,000 customers a minute and a release every day: what does that cost?

## Step 5: Blue/green (5 minutes)

Now release 3.1 without stopping anything. In `proxy/nginx.conf` move the `#`, so the two lines read:

```nginx
    # server web-blue:8000;    # idle
    server web-green:8000;     # live
```

Check the file, then tell nginx to read it again:

```bash
docker compose exec proxy nginx -t
docker compose exec proxy nginx -s reload
```

`nginx -t` must say `syntax is ok` and `test is successful`. Watch the second terminal: the version changes to `3.1` and `failed=` **does not move**. Refresh the browser: "Free delivery on orders over 200 ILS."

`reload` starts new nginx workers with the new file and lets the old ones finish the requests they already have, so no connection is dropped.

## Step 6: Rollback in one second (3 minutes)

A customer reports a problem with 3.1. Go back: move the `#` back (blue live, green idle) and reload:

```bash
docker compose exec proxy nginx -s reload
```

Version 3.0 is back, with zero failed requests, and 3.1 is still running for the developers to investigate. Then release 3.1 again (green live) the same way: you need green live for Lab 40.

**Question 106:** after Steps 5 and 6, how many requests failed? Why does blue/green not drop requests, while a restart does? What does it cost (think about servers and memory)?

## Step 7: A canary (8 minutes)

Instead of all or nothing, send 1 customer in 10 to the new version. Replace the `upstream shop` block with:

```nginx
upstream shop {
    server web-blue:8000 weight=9;
    server web-green:8000 weight=1;
}
```

```bash
docker compose exec proxy nginx -s reload
for i in $(seq 1 50); do curl -s localhost:8080/ | grep -o 'version [0-9.]*'; done | sort | uniq -c
```

```text
     45 version 3.0
      5 version 3.1
```

If 3.1 had a bug, only 1 customer in 10 would meet it, and you would see it in the logs (`docker compose logs web-green`) before everyone did. Companies then go 10% → 50% → 100%.

Finish with green fully live again:

```nginx
upstream shop {
    # server web-blue:8000;    # idle
    server web-green:8000;     # live
}
```

```bash
docker compose exec proxy nginx -s reload
```

Stop `watch.sh` with **Ctrl+C**.

**Question 107:** you got about 45 and 5. When would a company choose a canary instead of switching everybody at once? What must they watch during a canary?

## Step 8: Save your work

```bash
git add web.py compose.yaml proxy/nginx.conf watch.sh
git commit -m "Blue/green releases behind the gateway, version 3.1"
git push
```

Leave the stack running for Lab 40.

## Common problems

| Message | What to do |
|---|---|
| `pull access denied for shop-web` | you skipped Step 1: `docker build --build-arg APP_VERSION=3.1 -t shop-web:3.1 .` |
| `host not found in upstream "web-green:8000"` | `web-green` is not running: `docker compose up -d`, then reload |
| `nginx: [emerg] unexpected "}"` | a `;` is missing after a `server` line: fix and run `nginx -t` again |
| `no live upstreams` / every request 502 | both `server` lines have a `#`: keep exactly one live |
| version does not change after reload | the `#` was moved in a different file, or not saved |
| `./watch.sh: Permission denied` | `chmod +x watch.sh` |

## Done when

You released 3.1 with zero failed requests, rolled back and forward again, saw a 9 to 1 canary, green is live, and you can answer Questions 105 to 107.

## Submit in Google Classroom

Your answers to Questions 105 to 107, and the last line of `watch.sh` after Step 4 and after Step 6.

---

Previous: [Lab 38](lab-38-a-new-service-behind-the-gateway.md) · Next: [Lab 40](lab-40-upgrade-the-data-safely.md) · [All labs](../README.md)
