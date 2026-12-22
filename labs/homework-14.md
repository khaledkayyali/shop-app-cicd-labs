# Homework 14: A cache layer, a release robot and a modernization plan

**Session 14 · about 3 hours · GitHub Codespaces · submit in Google Classroom**

You finish Session 14 with a gateway, two colours, a reviews service and a database. In this homework you add a fourth layer (a **cache**), automate the release you did by hand, and write the modernization plan a real company would ask you for.

| Part | What | Points |
|---|---|---|
| A | Labs 38 to 40 and Questions 102 to 110 | 15 |
| B | A Redis cache layer (B1) and a release script (B2) | 40 |
| C | A modernization plan for "OldBooks" | 20 |
| D | Five questions in your own words | 25 |
| Bonus | A canary for testers only | +10 |

Start the stack from Lab 40: `docker compose up -d` (blue live, green idle). Nothing in this homework uses AWS.

## Part A: The labs (15 points)

Labs 38, 39 and 40 done and pushed, with your answers to Questions 102 to 110.

## Part B1: A cache layer (25 points)

Every page asks MySQL for the products, although they change maybe once a day. A **cache** keeps a recent answer in memory (Redis) and answers from there.

1. Add `redis==5.2.1` to `requirements.txt`.

2. In `web.py`, add `import redis` under `import pymysql`, and these lines under the `SHOW_STOCK` line:

```python
REDIS_HOST = os.environ.get("REDIS_HOST")  # e.g. "cache"; no value = no cache
CACHE_SECONDS = int(os.environ.get("CACHE_SECONDS", "30"))
cache = redis.Redis(host=REDIS_HOST, port=6379, socket_timeout=0.5) if REDIS_HOST else None
```

3. Add this function above `get_reviews()`:

```python
def get_products_cached():
    """Ask the cache first; on a miss, ask MySQL and keep the answer for CACHE_SECONDS.
    Returns (products, source). The cache is optional: if Redis is down, go to MySQL."""
    if cache is not None:
        try:
            cached = cache.get("products")
            if cached is not None:
                return json.loads(cached), "cache"
        except redis.RedisError:
            pass
    products = get_products()
    if cache is not None and products is not None:
        try:
            cache.set("products", json.dumps(products, default=str), ex=CACHE_SECONDS)
        except redis.RedisError:
            pass
    return products, "database"
```

4. In `home()`, use it, and show where the answer came from:

```python
        products, source = get_products_cached()
```

```python
        page += f"<h2>Products ({len(products)})</h2><ul>{rows}</ul><p>Products from the {source}.</p>"
```

5. In `compose.yaml`: add a `cache` service (`image: redis:7.4-alpine`, `expose: ["6379"]`, `restart: unless-stopped`); in `x-web` add `REDIS_HOST: cache` and `CACHE_SECONDS: "30"` to the environment and `cache: {condition: service_started}` to `depends_on`; give `web-green` the image `shop-web:3.2` with `SHOW_STOCK: "on"`.

6. Build 3.2 and release it to green the Lab 39 way (health check, move the `#`, `nginx -t`, reload):

```bash
docker build --build-arg APP_VERSION=3.2 -t shop-web:3.2 .
docker compose up -d
```

7. Test, and copy each output into your answer:
   - Refresh twice: the first page says *from the database*, the second *from the cache*.
   - Change a price in MySQL (`UPDATE products SET price = 40 WHERE name = "Coffee mug";`). For how long does the page still show the old price? Why?
   - `docker compose stop db`: what does the page show for the next seconds, and after 30 seconds? Start `db` again.
   - `docker compose stop cache`: does the shop still work? Where do the products come from? Start `cache` again.

Write 3 to 5 sentences: what the cache layer gives (speed, load on MySQL, resilience) and what it costs (stale data, one more service).

## Part B2: A release robot (15 points)

You released by hand three times in Lab 39 and 40. Save this as `release.sh`, then `chmod +x release.sh`:

```bash
#!/bin/bash
# Homework 14, Part B2: release to one colour safely.
# Usage: ./release.sh green   (or: ./release.sh blue)
set -euo pipefail

target="${1:-}"
case "$target" in
  blue) other=green ;;
  green) other=blue ;;
  *) echo "Usage: $0 blue|green"; exit 1 ;;
esac

# 1. Never switch to a colour that is not healthy
echo "Checking web-$target ..."
if ! docker compose exec -T proxy wget -qO- "http://web-$target:8000/health"; then
  echo
  echo "web-$target is not healthy. Release stopped: web-$other stays live."
  exit 1
fi
echo

# 2. Make the target live and the other idle
sed -i \
  -e "s|^    server web-$other:8000;.*|    # server web-$other:8000;    # idle|" \
  -e "s|^    # server web-$target:8000;.*|    server web-$target:8000;     # live|" \
  proxy/nginx.conf

# 3. Check the new configuration, then reload without dropping connections
docker compose exec -T proxy nginx -t
docker compose exec -T proxy nginx -s reload

echo "web-$target is live. To roll back: $0 $other"
```

1. Under each numbered comment, explain in your own words what the lines do and why.
2. Run `./release.sh blue`, then `./release.sh green`, with `./watch.sh` running in a second terminal. Copy the `failed=` numbers.
3. Prove the safety check: `docker compose stop web-blue`, then `./release.sh blue`. Copy the output. Which colour is still live? Start `web-blue` again.
4. Commit `release.sh`.

## Part C: A modernization plan (20 points)

"OldBooks" is an online bookshop: one PHP application on **one** virtual machine, with its MySQL database on the same machine. Releases happen once a month on Friday night: the shop is closed for 30 minutes, files are copied by FTP, and the database is changed by hand. Last month a release failed and the shop was down for 4 hours. The owners want weekly releases with no downtime.

Write `modernization-plan.md` (one to two pages) with:

1. **Which of the 7 Rs** you choose for the first step and why (Session 11).
2. **The target picture:** the layers and services, drawn as text or a diagram (gateway, app, new services, cache, database).
3. **The first service you would take out** with the strangler fig pattern, and why that one.
4. **How releases will work:** the strategy (rolling, blue/green or canary), how a rollback is done, and how fast.
5. **How database changes will work:** backups, expand and contract, who runs migrations and when.
6. **Three risks** and what you would do about each one.

## Part D: Questions (25 points, 5 each)

1. Give two advantages and two costs of splitting a monolith into services. When is it better to **stay** a monolith?
2. Compare a restart, blue/green and a canary in a table: downtime, extra servers needed, speed of rollback, how many users see a bug.
3. Why must a database change be **backward compatible** while two versions of the app run? Show expand and contract with an example of **removing** a column.
4. What is a **feature flag**? How did you use one in Lab 40, and what is one risk of having many flags?
5. In our stack, nginx sometimes had to be reloaded after containers were recreated. Why? What would a platform like Kubernetes do for us here (service names, rolling updates, health checks)?

## Bonus: a canary for testers only (+10 points)

Instead of 1 random customer in 10, send only your own testers to the new version: requests with the header `X-Canary: 1` go to green, everyone else to blue. Use this `proxy/nginx.conf` (keep a copy of yours first):

```nginx
# Homework 14 bonus: testers who send the header "X-Canary: 1" get web-green; everyone else gets web-blue.
map $http_x_canary $pool {
    default shop;
    "1"     canary;
}

upstream shop {
    server web-blue:8000;
}

upstream canary {
    server web-green:8000;
}

server {
    listen 80;

    location /api/reviews {
        proxy_pass http://reviews:8001;
        proxy_set_header Host $host;
    }

    location / {
        proxy_pass http://$pool;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
```

```bash
docker compose exec proxy nginx -t && docker compose exec proxy nginx -s reload
curl -s localhost:8080/ | grep -o 'version [0-9.]*'
curl -s -H "X-Canary: 1" localhost:8080/ | grep -o 'version [0-9.]*'
```

Copy both outputs, explain what `map` does in two sentences, and say when a header canary is better than a percentage canary.

## Submit in Google Classroom

- Part A: answers to Questions 102 to 110
- Part B1: the four test outputs and your sentences
- Part B2: your explanations, the `failed=` numbers and the output of the safety check
- Part C: `modernization-plan.md` (link to it in your repository)
- Part D: your five answers
- Bonus: the two outputs and your explanation

At the end: `docker compose down` (without `-v`) and stop your codespace.

---

Previous: [Lab 40](lab-40-upgrade-the-data-safely.md) · Next session: [Lab 41](lab-41-your-first-cluster.md) · [All labs](../README.md)
