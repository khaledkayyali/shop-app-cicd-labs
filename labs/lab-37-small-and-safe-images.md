# Lab 37: Small, fast and safe images

**Session 13 · 35 minutes · GitHub Codespaces**

**Goal:** measure shop-app's image, find a password inside it, then improve it step by step: keep secrets out, use a small base image, order the layers so rebuilds take seconds, run as a normal user with a real web server, and scan it for known vulnerabilities. You fill in a table as you go.

**Words you will need:** `.dockerignore` · base image · `slim` · layer cache · non-root user · gunicorn · vulnerability scan · Trivy

You continue in the codespace from Lab 36. Your `Dockerfile` is still the Lab 33 version (`FROM python:3.12`, `COPY . .` before `pip install`).

Copy this table into a file `image-report.md` in your repository and fill it in during the lab:

```markdown
| Image | Base | Size | Rebuild after a one-line change | Runs as | HIGH + CRITICAL |
|---|---|---|---|---|---|
| shop-app:fat | python:3.12 | | | | |
| shop-app:slim | python:3.12-slim | | | | |
| shop-app:2.0 | python:3.12-slim | | | | |
```

## Step 1: Measure the starting point

```bash
docker build -t shop-app:fat .
docker images shop-app
docker history shop-app:fat
docker run --rm shop-app:fat whoami
```

Write the size of `shop-app:fat` in the table, and who it runs as (`root`). In `docker history`, find the biggest layers: they come from `python:3.12`, a full Debian with compilers, documentation and hundreds of packages.

## Step 2: A password inside the image

```bash
docker run --rm shop-app:fat ls -a
docker run --rm shop-app:fat cat .env
```

Your database passwords are **inside the image**, and so is the whole `.git` folder with your project's history. `COPY . .` copied everything in the folder. If you pushed this image to Docker Hub, anyone could read them.

**Question 99:** why did `.env` end up in the image, although it is not in Git? Name two things that keep secrets out of images.

## Step 3: `.dockerignore`

Create `.dockerignore` next to the `Dockerfile`. It works like `.gitignore`, for the build context:

```text
# What never goes into the image
.git
.github
.env
__pycache__/
*.pyc
.pytest_cache/
.venv/
venv/
labs/
*.md
compose.yaml
```

```bash
docker build -t shop-app:fat .
docker run --rm shop-app:fat ls -a
```

No `.env`, no `.git`. The build also starts faster: Docker sends less to the builder (look at `transferring context` in the output).

## Step 4: A smaller base image

In the `Dockerfile`, change the first line to:

```dockerfile
FROM python:3.12-slim
```

```bash
docker build -t shop-app:slim .
docker images shop-app
```

Write the new size in the table. `slim` is the same Debian and the same Python, without compilers and extra tools.

Now measure a rebuild. Change one character in `web.py` (for example add `!` after `Welcome to {STORE_NAME}`), then:

```bash
time docker build -t shop-app:slim .
```

Write the `real` time in the table. Look at the output: `pip install` ran again, although the packages did not change.

## Step 5: Order the layers for the cache

Docker reuses a layer only if its instruction and **all the layers before it** are unchanged. With `COPY . .` first, any code change breaks the cache of everything after it. Copy the list of packages first, install them, and copy the code last:

```dockerfile
FROM python:3.12-slim

WORKDIR /app

# Dependencies first: this layer is rebuilt only when requirements.txt changes
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Then the code
COPY . .

ENV APP_VERSION=1.1
EXPOSE 8000
CMD ["python", "web.py"]
```

(If you did Homework 12, keep your `ARG APP_VERSION` and `ENV APP_VERSION=$APP_VERSION` lines instead of `ENV APP_VERSION=1.1`.)

Build once, change one character in `web.py` again, and measure:

```bash
docker build -t shop-app:slim .
time docker build -t shop-app:slim .
```

The `RUN pip install` line now says `CACHED`. Write the new time next to the first one, for example `35 s → 3 s`. `--no-cache-dir` keeps pip's download cache out of the image.

## Step 6: Not as root, and a real web server

Replace the whole `Dockerfile` with the final version:

```dockerfile
# shop-app's image: small, fast to rebuild and safe.
FROM python:3.12-slim

# No .pyc files, and logs go out at once (twelve-factor: logs are a stream)
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Dependencies first: rebuilt only when requirements.txt changes
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Then the code (.dockerignore keeps .git, .env and caches out)
COPY . .

# The version is given at build time: docker build --build-arg APP_VERSION=2.0
ARG APP_VERSION=dev
ENV APP_VERSION=$APP_VERSION

# Never run as root
RUN useradd --create-home --uid 10001 app
USER app

EXPOSE 8000

# A production server instead of Flask's development server
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "--access-logfile", "-", "web:app"]
```

```bash
docker build --build-arg APP_VERSION=2.0 -t shop-app:2.0 .
docker images shop-app
docker run --rm shop-app:2.0 whoami
```

`app`, not `root`. Fill in the row for `shop-app:2.0` (size and user).

**Question 100:** why should a container not run as `root`? What could an attacker do as root inside the container who breaks into the app, that the user `app` cannot?

## Step 7: Scan for known vulnerabilities

**Trivy** compares every package in an image with public lists of known security problems (CVEs). It runs as a container too: we give it Docker's socket so it can read your local images. The first run downloads its database (about a minute).

```bash
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.58.1 \
  image --scanners vuln --severity HIGH,CRITICAL --quiet shop-app:fat | grep Total
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.58.1 \
  image --scanners vuln --severity HIGH,CRITICAL --quiet shop-app:2.0 | grep Total
```

Each image prints one `Total:` line for the operating system packages and one for the Python packages. Add them up and write the sum for `fat` and `2.0` in the table. The numbers change every week as new problems are found: what matters is the difference.

**Question 101:** compare `fat` and `2.0`: size, vulnerabilities, rebuild time and user. Why does a smaller base image usually have fewer vulnerabilities? Does zero HIGH findings mean the image is safe?

## Step 8: Use it

`compose.yaml` builds from your `Dockerfile`, so the next `up` uses the new one:

```bash
docker compose up -d --build
docker compose logs web | tail -5
```

The log now shows `Listening at: http://0.0.0.0:8000` and `Booting worker with pid`: gunicorn, with two workers. Open port 8000: the products are there, and the page still works.

Save your work (never `.env`):

```bash
git add Dockerfile .dockerignore web.py image-report.md
git commit -m "Small, fast and safe shop-app image"
git push
```

## Step 9: Clean up

```bash
docker compose down -v
docker image rm shop-app:fat shop-app:slim
docker image prune -f
docker system df
```

`docker system df` shows how much space images, containers and volumes still use. Then stop your codespace: github.com → your picture → **Your codespaces** → **⋯** → **Stop codespace**.

## Common problems

| Message | What to do |
|---|---|
| `cat: .env: No such file or directory` in Step 2 | Your `.env` was already ignored. Check that `.env` exists in the folder (`ls -a`) and that you built with `COPY . .`. |
| `useradd: command not found` | The base image is Alpine (`apk` world). Use `python:3.12-slim`. |
| `PermissionError` when the app writes a file | The user `app` cannot write to `/app`. shop-app writes nothing; if your app must, write to `/tmp` or a volume. |
| `gunicorn: executable file not found` | `gunicorn` is missing in `requirements.txt`; rebuild. |
| Trivy: `unable to initialize a scanner` or no output | Check the `-v /var/run/docker.sock:/var/run/docker.sock` part and the image name; wait for the database download. |
| `time` shows no change | You did not change `web.py` between the two builds, so everything was cached. |

## Done when

Your table is complete, your final image is small, has no secrets, rebuilds in seconds after a code change, runs as `app` with gunicorn, and works in Compose; everything is cleaned up, and you can answer Questions 99 to 101.

## Submit in Google Classroom

Your answers to Questions 99 to 101, your final `Dockerfile`, and your filled-in `image-report.md`.

---

Previous: [Lab 36](lab-36-compose.md) · Next: [Homework 13](homework-13.md) · [All labs](../README.md)
