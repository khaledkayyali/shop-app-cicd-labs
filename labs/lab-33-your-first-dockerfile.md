# Lab 33: Your first Dockerfile

**Session 12 · 40 minutes · GitHub Codespaces**

**Goal:** turn shop-app into a small web application, write the Dockerfile that packages it with Python and everything it needs, build the image, run it with different settings, and see how the build cache reacts when you change one line.

**Words you will need:** Dockerfile · build context · layer · tag · `docker build` · `ENV` · `CMD` · build cache

Work in the codespace on **your** `shop-app` repository from Lab 32.

## Step 1: shop-app becomes a web app

Until now shop-app printed two lines and stopped. A container for a web shop must keep running and answer requests, so we add a tiny web server with **Flask**.

In the codespace, create the file `web.py` next to `app.py` and `config.py` (Explorer on the left → **New File**):

```python
"""shop-app as a small web app, ready to run in a container (Session 12)."""
import os
import socket

from flask import Flask, jsonify

import config

app = Flask(__name__)

# Settings come from the environment first, then from config.py (twelve-factor: config)
STORE_NAME = os.environ.get("STORE_NAME", config.STORE_NAME)
CURRENCY = os.environ.get("CURRENCY", config.CURRENCY)
APP_VERSION = os.environ.get("APP_VERSION", "dev")


@app.get("/")
def home():
    return (
        f"<h1>Welcome to {STORE_NAME}</h1>"
        f"<p>Prices are in {CURRENCY}.</p>"
        f"<p>Served by container {socket.gethostname()} · version {APP_VERSION}</p>"
    )


@app.get("/health")
def health():
    return jsonify(status="ok")


if __name__ == "__main__":
    # 0.0.0.0 = listen on every network card of the container, not only inside it
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "8000")))
```

Your `config.py` must have `STORE_NAME` and `CURRENCY` (the starter project has both). Then create `requirements.txt` with one line:

```text
Flask==3.1.2
```

Try it **without** Docker first:

```bash
pip install -r requirements.txt
python web.py
```

Open port **8000** from the **PORTS** tab: "Welcome to Shop App". Stop it with **Ctrl+C**.

It works on this codespace because Python 3 and Flask are installed here. On another computer you would have to install the same Python and the same Flask first. The image will carry them with it.

## Step 2: The Dockerfile

Create a file named exactly `Dockerfile` (capital D, no extension) in the same folder:

```dockerfile
# Session 12: the first Dockerfile for shop-app.
# It works, but it is not optimised yet: Session 13 makes it small, fast to rebuild and safe.

# Start from an image that already has Python 3.12 (on Debian Linux)
FROM python:3.12

# All following commands run in /app inside the image
WORKDIR /app

# Copy everything from the build context (this folder) into /app
COPY . .

# Install the packages the app needs, inside the image
RUN pip install -r requirements.txt

# A setting the app reads (it can be changed when the container starts)
ENV APP_VERSION=1.0

# Documentation: the app listens on port 8000
EXPOSE 8000

# The command every container of this image runs
CMD ["python", "web.py"]
```

Each instruction that changes files (`COPY`, `RUN`) adds a **layer** to the image.

## Step 3: Build the image

```bash
docker build -t shop-app:1.0 .
```

The final `.` is the **build context**: the folder whose files Docker may `COPY`. Read the output: one line per instruction (`[1/4] FROM`, `[2/4] WORKDIR`, …). The first build downloads the Python image and takes a minute or two.

```bash
docker images shop-app
docker history shop-app:1.0
```

Write down the size of `shop-app:1.0`: about **1 GB**. `docker history` shows every layer and its size. Most of it comes from `python:3.12`, which contains a full Debian with compilers. We shrink this in Session 13.

## Step 4: Run it

```bash
docker run -d --name shop -p 8000:8000 shop-app:1.0
docker ps
curl localhost:8000
```

Open port 8000 from the PORTS tab. The page says `Served by container` followed by an ID: compare it with the CONTAINER ID column of `docker ps`. They are the same.

```bash
curl localhost:8000/health
docker logs shop
```

## Step 5: One image, different settings

Run the **same** image with other settings, using `-e`:

```bash
docker rm -f shop
docker run -d --name shop -p 8000:8000 -e STORE_NAME="Sara's Shop" -e CURRENCY=USD shop-app:1.0
curl localhost:8000
```

The image did not change, only its environment. This is how one image runs in dev, test and prod: the settings come from outside.

**Question 87:** where did "Shop App" come from in Step 4, and "Sara's Shop" in Step 5? Why is changing the setting with `-e` better than editing `config.py` and building a new image for every environment?

## Step 6: The 127.0.0.1 trap

Start a second container from the same image, but with Flask's own `run` command, which listens on `127.0.0.1` by default:

```bash
docker run -d --name trap -p 8001:8000 shop-app:1.0 flask --app web run --port 8000
curl localhost:8001
docker logs trap
```

`curl` fails (`Connection reset by peer` or `Empty reply from server`), although the log says `Running on http://127.0.0.1:8000`. The command you write after the image name replaces the image's `CMD`.

**Question 88:** why does the app in `trap` not answer, although it is running? What would you add to the command to fix it? Try your fix on port 8002, then remove both: `docker rm -f trap` (and your fix container).

## Step 7: Change one line, build again

Edit `web.py`: change `Welcome to` into `Welcome back to`. In the `Dockerfile`, change `ENV APP_VERSION=1.0` into `ENV APP_VERSION=1.1`. Build a new version:

```bash
docker build -t shop-app:1.1 .
```

Watch the output: which steps say `CACHED`, and which run again? `pip install` runs again, although `requirements.txt` did not change.

```bash
docker images shop-app
docker rm -f shop
docker run -d --name shop -p 8000:8000 shop-app:1.1
curl localhost:8000
```

Both tags, `1.0` and `1.1`, are listed. The page says "Welcome back" and `version 1.1`.

**Question 89:** after your one-line change, which build steps were `CACHED` and which ran again? Explain why `pip install` ran again. *Hint: Docker reuses a layer only if the instruction and everything before it are unchanged. What does `COPY . .` copy?*

## Step 8: Save your work

Commit `web.py`, `requirements.txt` and `Dockerfile` to GitHub, with the **Source Control** panel on the left (third icon: write a message, **Commit**, then **Sync Changes**) or in the terminal:

```bash
git add web.py requirements.txt Dockerfile
git commit -m "Run shop-app as a web app in a container"
git push
```

Keep the container `shop` and the image `shop-app:1.1`: Lab 34 ships them.

## Common problems

| Message | What to do |
|---|---|
| `failed to read dockerfile: open Dockerfile: no such file` | The file must be called `Dockerfile` and be in the folder where you run `docker build`. |
| `ERROR: Could not open requirements file` | `requirements.txt` is missing or in another folder. |
| `ModuleNotFoundError: No module named 'config'` | `config.py` is not in the same folder as `web.py`. |
| The container stops at once (`Exited (1)`) | `docker logs shop` shows the Python error. |
| `KeyError` or wrong name on the page | Check the spelling of `STORE_NAME` in `-e`. |
| Port 8000 does not appear in PORTS | Click **Add Port**, type 8000. |

## Done when

`shop-app:1.0` and `shop-app:1.1` exist, the container `shop` serves version 1.1, your files are on GitHub, and you can answer Questions 87 to 89.

## Submit in Google Classroom

Your answers to Questions 87 to 89, your `Dockerfile`, and the output of `docker images shop-app`.

---

Previous: [Lab 32](lab-32-your-first-containers.md) · Next: [Lab 34](lab-34-ship-it.md) · [All labs](../README.md)
