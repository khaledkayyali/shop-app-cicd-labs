# Homework 10: Two environments from one set of modules

**After Session 10 · before Session 11 · about 3 hours · 100 points (+10 bonus)**

Companies run the same infrastructure more than once: a small `dev` copy for testing and a bigger `prod` copy for customers. With modules, each copy is a short folder that calls the same modules with different inputs. You build both, read both plans, and apply only `dev`.

**Before you start:** sign in, choose **eu-central-1**, open CloudShell. You need your Lab 27 modules in `~/tf/stack/modules/`. **Destroy everything at the end**, right after your screenshots: the account holds only a few VPCs.

## Part A: Labs 26 to 28 (15 points)

Labs 26, 27 and 28 are done, Questions 66 to 74 are answered, and you submitted the link to your merged pull request from Lab 28.

## Part B: dev and prod (40 points)

Build this layout. The modules are **copied** from Lab 27 (or moved: either is fine).

```text
~/tf/envs/
├── modules/
│   ├── network/     (from Lab 27)
│   └── web/         (from Lab 27)
├── dev/
│   ├── main.tf
│   ├── versions.tf
│   └── terraform.tfvars
└── prod/
    ├── main.tf
    ├── versions.tf
    └── terraform.tfvars
```

```bash
mkdir -p ~/tf/envs/dev ~/tf/envs/prod
cp -r ~/tf/stack/modules ~/tf/envs/
```

Each environment folder is its own root module, with its **own state**. Its `main.tf` calls `../modules/network` and `../modules/web`. The two environments differ only in their inputs:

| Input | dev | prod |
|---|---|---|
| name prefix | `<yourname>-dev` | `<yourname>-prod` |
| `vpc_cidr` | `10.10.0.0/16` | `10.20.0.0/16` |
| web servers | **one**, in `public-a` only | **two**, in `public-a` and `public-b` |
| page title | `Shop App DEV` | `Shop App` |

*Hint for one server:* the web module takes a map of subnets. In `dev`, pass only one entry with a `for` expression and an `if`:

```hcl
subnets = { for name, id in module.network.public_subnets : name => id if name == "public-a" }
```

Then:

1. In `prod`: `terraform init` and `terraform plan` **only**. Copy the summary line. It must be `Plan: 15 to add`. **Never apply prod.**
2. In `dev`: `terraform init`, `plan` (it must be `Plan: 14 to add`), then `apply`.
3. `curl` the dev URL and copy the first line of the page.
4. Run `diff ~/tf/envs/dev/main.tf ~/tf/envs/prod/main.tf` and copy the output. It should be only a few lines.
5. `terraform destroy` in `dev`, then check that this prints `[]`:

```bash
aws ec2 describe-vpcs --filters "Name=tag:Name,Values=<yourname>-*" --query 'Vpcs[].VpcId'
```

If `apply` fails with `VpcLimitExceeded`, the account is full: wait an hour and try again, and tell your instructor in Discord.

Submit: both `main.tf` files, the two plan summary lines, the page line, the `diff`, and the destroy check. In two or three sentences: what would you change in this layout if `dev` and `prod` were in **different AWS accounts**?

## Part C: Make the network module easy to use (20 points)

A good module explains itself. In `~/tf/envs/modules/network/`:

1. Give **every** variable and output a `description`. (Most already have one.)
2. Add a validation to `var.subnets`: every `az` must start with `eu-central-1`. *Hint:* `alltrue([for s in var.subnets : startswith(s.az, "eu-central-1")])`.
3. Write `README.md` for the module: one sentence on what it builds, a table of inputs (name, type, default, description), a table of outputs, and an example `module` block.
4. Prove the validation works: in `dev`, pass a `subnets` map with one subnet in `us-east-1a`, run `plan`, and copy the error. Then remove it.

Submit the module's `variables.tf`, `README.md`, and the error message.

## Part D: Four questions (25 points)

Answer each in 4 to 6 sentences, in your own words.

1. **`count` or `for_each`?** Explain the difference with your own example from Lab 26, Step 4. When is `count` still the right tool? *Hint: think of `count = var.enabled ? 1 : 0`.*
2. **When not to make a module.** Your teammate wants to wrap every single resource in its own module. Give two reasons against, and one sign that something **should** become a module.
3. **Registry modules.** The public module `terraform-aws-modules/vpc/aws` builds VPCs with hundreds of options. Give two advantages and two risks of using it instead of your own network module. Why must you always set `version`?
4. **A pipeline for production.** Your Lab 28 pipeline only checks code. List the stages a company's Terraform pipeline goes through, from opening a pull request to a change in production. Where does a human approve, and how does the pipeline sign in to AWS without a stored key?

## Bonus: lint in the pipeline (+10 points)

Add **TFLint** to your Lab 28 workflow, after **Validate**:

```yaml
      - uses: terraform-linters/setup-tflint@v4

      - name: Lint
        run: tflint --recursive
```

Open a pull request that adds a variable nobody uses, for example `variable "unused" { type = string }` in `infra/main.tf`. Show the warning TFLint prints, then remove the variable. Submit the link to the pull request and one sentence on what TFLint caught that `validate` did not.

## Submit in Google Classroom

- Part A: the Lab 28 pull request link
- Part B: the files, outputs, `diff` and your two or three sentences
- Part C: `variables.tf`, `README.md` and the error
- Part D: your four answers
- (bonus) the pull request link and your sentence

---

Previous: [Lab 28](lab-28-terraform-in-a-pipeline.md) · Next session: [Lab 29](lab-29-remote-state-and-locking.md) · [All labs](../README.md)
