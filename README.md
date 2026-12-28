# Shop App: course labs

Starter project and lab instructions for the DevOps course, from **Session 4** on.

- **Session 4:** shop-app gets a robot. Every push and pull request is tested, and every merge to `main` publishes a web page.
- **Session 5:** the robot gets stricter: test coverage, Ruff, security scans and a quality gate.
- **Sessions 6 to 8:** shop-app moves to AWS: storage, servers, a load balancer, Auto Scaling, its own network and a managed database.
- **Session 9:** infrastructure as code. Everything we clicked, written in Terraform: build it with one command, change it safely, delete it with another.
- **Sessions 10 and 11:** Terraform the way teams use it: loops, modules, a pipeline that checks every change, state in S3 with a lock, importing what was built by hand, and a first look at modern app architecture.
- **Sessions 12 and 13:** Docker. shop-app becomes a web app in a container, travels through Docker Hub to a server on AWS, gets a database with Docker Compose, and ends as a small, fast and safe image.
- **Session 14:** modernization. A new service behind a gateway, releases without downtime (blue/green, rollback, canary) and database changes that never break the running shop.
- **Sessions 15 to 21:** Kubernetes. shop-app moves to a cluster: Pods and Deployments first, then networking, configuration, access control, workloads, troubleshooting and CKAD practice.

## Which repository do I work in?

**You already have `shop-app` on GitHub from Labs 1 to 6.** Keep using yours. Read the labs here, and do the work in your own repository.

**You don't have `shop-app`, or yours is broken.** Make your own copy of this one:

1. Click **Use this template** (top right), then **Create a new repository**.
2. Name it `shop-app` and choose **Public**. Pages and branch protection need a public repository on a free account.
3. Clone your copy over SSH and start Lab 7:

```bash
cd ~
git clone git@github.com:<your-username>/shop-app.git
cd shop-app
```

Do not push to this repository. Always work in your own copy.

## The labs

### Session 4: GitHub Actions and CI/CD

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 7](labs/lab-07-first-workflow.md) | Your first workflow | 15 minutes |
| [Lab 8](labs/lab-08-tests-that-run-themselves.md) | Tests that run themselves | 25 minutes |
| [Lab 9](labs/lab-09-faster-and-stricter.md) | Parallel jobs, matrix, required checks | 25 minutes |
| [Lab 10](labs/lab-10-ship-it.md) | Deploy to GitHub Pages | 20 minutes, finish at home |
| [Homework 4](labs/homework-04.md) | Test-first coupons and a robot for your journal | about 2.5 hours |

### Session 5: Code Quality and Security in CI

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 11](labs/lab-11-coverage.md) | Test coverage and a minimum in CI | 25 minutes |
| [Lab 12](labs/lab-12-ruff-and-pre-commit.md) | Ruff and a pre-commit hook | 25 minutes |
| [Lab 13](labs/lab-13-security-checks.md) | Bandit, pip-audit, Dependabot and CodeQL | 25 minutes |
| [Lab 14](labs/lab-14-quality-gate.md) | A quality gate with SonarQube Cloud | 15 minutes, finish at home |
| [Homework 5](labs/homework-05.md) | Branch coverage and a Markdown linter for your journal | about 2.5 hours |

### Session 6: AWS Fundamentals and Services

Use the AWS user your instructor sent you, in region **Europe (Frankfurt) eu-central-1**. Every name you create starts with your first name, and you delete everything at the end of each lab.

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 15](labs/lab-15-your-aws-account.md) | Your AWS account, IAM and CloudShell | 15 minutes |
| [Lab 16](labs/lab-16-s3-storage.md) | Store files in S3 | 25 minutes |
| [Lab 17](labs/lab-17-your-first-server.md) | Your first server on EC2 | 30 minutes |
| [Homework 6](labs/homework-06.md) | The same server from the command line | about 2.5 hours |

### Session 7: AWS Infrastructure

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 18](labs/lab-18-inside-the-server.md) | Inside the server: SSH, metadata, EBS, snapshots | 25 minutes |
| [Lab 19](labs/lab-19-load-balancer-and-auto-scaling.md) | A load balancer and Auto Scaling | 35 minutes |
| [Lab 20](labs/lab-20-self-healing-and-cleanup.md) | Self-healing, scaling and cleanup | 30 minutes |
| [Homework 7](labs/homework-07.md) | Update without downtime | about 2.5 hours |

### Session 8: Advanced networks, VPC and RDS

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 21](labs/lab-21-your-own-vpc.md) | Your own network: VPC, subnets, route tables | 30 minutes |
| [Lab 22](labs/lab-22-database-in-a-private-subnet.md) | A database in a private subnet | 35 minutes |
| [Homework 8](labs/homework-08.md) | The network as code, and five design questions | about 3 hours |

### Session 9: Terraform and OpenTofu fundamentals

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 23](labs/lab-23-terraform-first-steps.md) | Terraform in CloudShell: init, plan, apply, destroy | 30 minutes |
| [Lab 24](labs/lab-24-a-web-server-as-code.md) | A web server as code: variables, data sources, outputs | 40 minutes |
| [Lab 25](labs/lab-25-change-drift-and-destroy.md) | Change, drift and destroy | 35 minutes |
| [Homework 9](labs/homework-09.md) | The Lab 21 network in Terraform, and reading a plan | about 3 hours |

### Session 10: Terraform modules and automation

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 26](labs/lab-26-loops-and-expressions.md) | Loops and expressions: for_each, count, for, cidrsubnet | 35 minutes |
| [Lab 27](labs/lab-27-your-first-module.md) | Your first module: a network and a web tier from two modules | 45 minutes |
| [Lab 28](labs/lab-28-terraform-in-a-pipeline.md) | Terraform in a pipeline: GitHub Actions checks every pull request | 35 minutes |
| [Homework 10](labs/homework-10.md) | Two environments from one set of modules | about 3 hours |

### Session 11: IaC collaboration, reuse and modern architecture

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 29](labs/lab-29-remote-state-and-locking.md) | Remote state in S3, locking, versions | 35 minutes |
| [Lab 30](labs/lab-30-stacks-that-share-outputs.md) | Two stacks that share outputs, and a workspace | 35 minutes |
| [Lab 31](labs/lab-31-import-what-was-clicked.md) | Import what was built by hand, rename with moved | 30 minutes |
| [Homework 11](labs/homework-11.md) | A versioned module, a team runbook, modern app architecture | about 3 hours |

### Session 12: Docker basics: images, containers, Dockerfile

Labs 32 to 37 run in **GitHub Codespaces** (free for personal accounts) on your own `shop-app` repository, with a free Docker Hub account. Only Lab 34 uses AWS.

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 32](labs/lab-32-your-first-containers.md) | Your first containers: run, ports, exec, a container forgets | 35 minutes |
| [Lab 33](labs/lab-33-your-first-dockerfile.md) | Your first Dockerfile: shop-app as a web app in an image | 40 minutes |
| [Lab 34](labs/lab-34-ship-it.md) | Ship it: Docker Hub, then the same image on EC2 | 35 minutes |
| [Homework 12](labs/homework-12.md) | Versions, five broken containers, a robot that builds images | about 3 hours |

### Session 13: Docker Compose and image optimization

| Lab | Topic | Time in class |
|---|---|---|
| [Warm-up](labs/warmup-13-images-and-containers.md) | Review of Session 12: your own image, your own containers, three facts | 20 minutes |
| [Lab 35](labs/lab-35-volumes-and-networks.md) | Volumes and networks: data that survives, containers that find each other | 35 minutes |
| [Lab 36](labs/lab-36-compose.md) | shop-app and MySQL with Docker Compose | 40 minutes |
| [Lab 37](labs/lab-37-small-and-safe-images.md) | Small, fast and safe images: .dockerignore, slim, cache, non-root, scan | 35 minutes |
| [Homework 13](labs/homework-13.md) | Three layers on one machine: a proxy, two apps, a database | about 3 hours |

### Session 14: Application layers and modernization

Labs 38 to 40 continue the Compose stack from Session 13 in **GitHub Codespaces**. No AWS.

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 38](labs/lab-38-a-new-service-behind-the-gateway.md) | A new service behind the gateway: strangler fig, path routing, a shop that survives a failed service | 35 minutes |
| [Lab 39](labs/lab-39-release-without-downtime.md) | Release without downtime: restart vs blue/green, rollback in one second, a canary | 40 minutes |
| [Lab 40](labs/lab-40-upgrade-the-data-safely.md) | Upgrade the data safely: backup and restore, expand and contract, a feature flag | 35 minutes |
| [Homework 14](labs/homework-14.md) | A cache layer, a release robot and a modernization plan | about 3 hours |

### Session 15: Kubernetes fundamentals and architecture

Labs 41 to 43 run a free 3-node **kind** cluster inside **GitHub Codespaces**. No AWS.

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 41](labs/lab-41-your-first-cluster.md) | Your first cluster: kind, nodes, the control plane, kubectl and kubeconfig | 35 minutes |
| [Lab 42](labs/lab-42-shop-web-in-a-pod.md) | shop-web in a Pod: manifests, labels, logs, exec, port-forward, ImagePullBackOff | 40 minutes |
| [Lab 43](labs/lab-43-desired-state.md) | Desired state: a Deployment that heals, scales, survives a drained node and rolls back | 35 minutes |
| [Homework 15](labs/homework-15.md) | Two services in a namespace, four broken Pods and the API itself | about 3 hours |

### Session 16: Services, cluster DNS and Ingress

Labs 44 to 46 use the same free **kind** cluster in **GitHub Codespaces**, created again with ports to the outside. No AWS.

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 44](labs/lab-44-a-name-for-your-pods.md) | A name for your Pods: Services, endpoints, cluster DNS, `port` and `targetPort` | 35 minutes |
| [Lab 45](labs/lab-45-doors-into-the-cluster.md) | Doors into the cluster: NodePort, LoadBalancer, Helm, the Traefik gateway, a first Ingress | 40 minutes |
| [Lab 46](labs/lab-46-one-door-many-services.md) | One door, many services: rules by path and host, and reading 404, 502 and 503 | 35 minutes |
| [Homework 16](labs/homework-16.md) | Blue/green with one label, a staging shop and four broken roads | about 3 hours |

### Session 17: Settings, secrets, storage, HTTPS and the Gateway API

Labs 47 to 49 use the same free **kind** cluster in **GitHub Codespaces**. No AWS.

| Lab | Topic | Time in class |
|---|---|---|
| [Lab 47](labs/lab-47-settings-and-secrets.md) | Settings and secrets: ConfigMap, Secret, what may live in Git, when a Pod sees a change | 35 minutes |
| [Lab 48](labs/lab-48-a-database-that-remembers.md) | A database that remembers: PVC, PV, StorageClass, MySQL that survives a deleted Pod | 40 minutes |
| [Lab 49](labs/lab-49-https-and-the-new-door.md) | HTTPS and the new door: certificates, the Gateway API, a canary by weight | 35 minutes |
| [Homework 17](labs/homework-17.md) | A new password, a lost disk and four broken Pods | about 3 hours |

## Rules

- **YAML uses spaces, never tabs.** Two spaces per level. One wrong space breaks the file.
- **The labs give less help as you go.** Lab 7 gives you the whole file. By Lab 10 you write most of it yourself.
- **Never put a real password or token in a workflow file.** Secrets live in GitHub settings, not in Git.
- **AWS: never share your password, and never create access keys.** Use the console and CloudShell.
- **AWS: clean up after every lab.** A forgotten server or load balancer costs money every hour.
- **Terraform: never push `terraform.tfstate` or the `.terraform/` folder to GitHub.** The state holds IDs and secrets in plain text.
- **Kubernetes: never push a Secret as YAML.** base64 is not encryption. Passwords stay in `*.env` files and certificates in `certs/`, both ignored by Git and by Docker.
- **Docker: never put a password in a Dockerfile or in an image.** Passwords live in `.env` (ignored by Git and by `.dockerignore`); a Docker Hub token is used only with `docker login`.

## What is in this repository

| File | What it is |
|---|---|
| `app.py` | The shop app |
| `config.py` | Store name, price and currency |
| `.gitignore` | Keeps secrets, logs, the virtual environment and coverage files out of Git |
| `labs/` | The instructions for Labs 7 to 49 and Homeworks 4 to 17 |
| `tools/setup-terraform.sh` | Installs Terraform in AWS CloudShell (Lab 23, Step 1) |

## Submit in Google Classroom

Each lab says what to submit at its end. Questions are numbered across the course: Session 4 has Questions 12 to 20, Session 5 has 21 to 30, Session 6 has 31 to 39, Session 7 has 40 to 48, Session 8 has 49 to 56, Session 9 has 57 to 65, Session 10 has 66 to 74, Session 11 has 75 to 83, Session 12 has 84 to 92, Session 13 has 93 to 101, Session 14 has 102 to 110, Session 15 has 111 to 119, Session 16 has 120 to 128, and Session 17 has 129 to 137.
