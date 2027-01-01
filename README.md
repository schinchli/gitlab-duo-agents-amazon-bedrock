# GitLab Duo agents on Amazon Bedrock

Companion code for the article "How AI Agents Automate Merge Reviews, Patch Vulnerabilities, and Accelerate Delivery: GitLab DAP on AWS".

Two CloudFormation stacks: self-managed GitLab with its own AI Gateway on Amazon EC2, and an Amazon EKS cluster for the runners. The agents use Claude Sonnet 4.6 and Amazon Ergo 1.0 on Amazon Bedrock.

![GitLab Duo Agent Platform on AWS: GitLab and the AI Gateway on Amazon EC2, runners on Amazon EKS, and models on Amazon Bedrock](images/gitlab-duo-agent-platform-amazon-bedrock-reference-architecture-1.png)

This is not a high availability setup. GitLab, the AI Gateway and the NAT gateway each run as a single copy. For production, start from [GitLab's reference architectures](https://docs.gitlab.com/administration/reference_architectures/).

## What you need

- An AWS account with access to Claude Sonnet 4.6 and Amazon Ergo 1.0 on Amazon Bedrock
- A GitLab Ultimate licence or trial, and GitLab Credits for the agent runs
- The AWS CLI, `kubectl`, `helm`, `jq`, and `git`

## What is here

| Path | Purpose |
|---|---|
| `cloudformation/gitlab-ai-gateway.yaml` | Network, GitLab, AI Gateway with the LiteLLM proxy for Amazon Ergo, starter runner, roles, secrets |
| `cloudformation/eks.yaml` | EKS cluster, NAT gateway, ECR repository, release role |
| `demo/orders-api/` | The new project from Part 4 at its first commit, with both planted problems |
| `demo/orders-report.patch` | The change that automatic review checked, with its two planted bugs |
| `k8s/` | Namespaces, runner settings, the test application |
| `scripts/connect-models.sh` | Connects GitLab to the gateway and both models |
| `demo/juice-shop/` | Pipeline and agent settings to add to a copy of OWASP Juice Shop. Steps below |
| `diagrams/` | Editable Excalidraw architecture |

Follow the steps in the article, and run the commands from this folder unless a step says otherwise. The stacks bill while they run, so delete them when you finish.

> **For learning only.** `demo/orders-api` contains an SQL injection on purpose, the report patch contains two bugs on purpose, and Juice Shop is insecure by design. Don't deploy them anywhere public.

## Order of work

Each step ends with something you can check. Move on when it passes.

1. Deploy `gitlab-ai-gateway.yaml` and sign in (Part 1). **Check:** both gateway tests pass
2. Deploy `eks.yaml`, add the three runners (`agents`, `ci`, and `ci-release`), and pause the starter runner (Part 2). **Check:** all three show as online
3. Activate your licence or trial. Connect the gateway and both models in the GitLab admin area, then turn on the flows you want (Part 3). `scripts/connect-models.sh` does the connecting for you, but it runs as root on the GitLab machine, not from this folder. Its first lines list what it needs. **Check:** the connection test and GitLab's health check pass
4. Push `orders-api` and start the pipeline fixer (Part 4). **Check:** the agent's merge request turns the pipeline green

Start with Claude and `orders-api`. Amazon Ergo, Juice Shop, and the sandbox setting can wait until this works.

> **Don't re-run the first `deploy` command on a server you want to keep.** The template picks the newest Ubuntu image, so a later run can replace the GitLab machine and its data. If your home IP address changes, use the command in Part 1 of the article instead.

## Pipelines and scanners

Each scanner is one `include` line in `.gitlab-ci.yml`. The scanner jobs run on the `ci` runner.

| Scanner | Template | `orders-api` | `juice-shop` | GitLab tier |
|---|---|---|---|---|
| SAST | `Jobs/SAST.gitlab-ci.yml` | Yes | Yes | Free. Advanced SAST needs Ultimate |
| Secret detection | `Jobs/Secret-Detection.gitlab-ci.yml` | Yes | Yes | Free |
| Dependency scanning | `Jobs/Dependency-Scanning.v2.gitlab-ci.yml` | No | Yes | Ultimate |
| DAST, which tests the running app | `DAST.gitlab-ci.yml` | No | Yes | Ultimate |

Two variables matter in both projects. `GITLAB_ADVANCED_SAST_ENABLED` turns on Advanced SAST, and `AST_ENABLE_MR_PIPELINES` runs the scanners on merge requests too. Results appear in the pipeline and under **Secure > Vulnerability report**.

The commands below use `HOST`, your GitLab hostname, and `TOKEN`, an access token with the `api` scope. Part 1 of the article sets both.

### orders-api: tests, SAST and secret detection

Start here. Create the `demo` group (Part 3), then push the folder:

```bash
cp -R demo/orders-api ~/orders-api && cd ~/orders-api
git init -b main && git add . && git commit -m "Add the orders API and its first pipeline"
git remote add origin "https://$HOST/demo/orders-api.git"
git push -u origin main
```

The first pipeline fails on purpose. That is the job for the Fix CI/CD Pipeline agent.

### juice-shop: all four scanners, image build and deploy

Run this from the repository folder. It copies Juice Shop v20.5.0 and adds the pipeline, the agent settings, and the instructions for agents:

```bash
ECR=$(aws cloudformation describe-stacks --stack-name gitlab-dap-eks \
  --query "Stacks[0].Outputs[?OutputKey=='RepositoryUri'].OutputValue" --output text)

git clone --depth 1 --branch v20.5.0 https://github.com/juice-shop/juice-shop.git ~/juice-shop
rm -rf ~/juice-shop/.git
cp -R demo/juice-shop/.gitlab-ci.yml demo/juice-shop/.gitlab ~/juice-shop/
cat demo/juice-shop/AGENTS-section.md >> ~/juice-shop/AGENTS.md
sed -i.bak "s|ECR_REPOSITORY|$ECR|" ~/juice-shop/.gitlab/duo/agent-config.yml
rm ~/juice-shop/.gitlab/duo/agent-config.yml.bak
```

The pipeline also needs the registry address. Create the project first, set the variable, then push:

```bash
GROUP_ID=$(curl -fsS -H "PRIVATE-TOKEN: $TOKEN" "https://$HOST/api/v4/groups/demo" | jq .id)
curl -fsS -H "PRIVATE-TOKEN: $TOKEN" "https://$HOST/api/v4/projects" \
  -d name=juice-shop -d path=juice-shop -d "namespace_id=$GROUP_ID"
curl -fsS -H "PRIVATE-TOKEN: $TOKEN" "https://$HOST/api/v4/projects/demo%2Fjuice-shop/variables" \
  -d key=ECR_REPOSITORY -d "value=$ECR"

cd ~/juice-shop
git init -b main && git add -f . # -f: Juice Shop ships files that its own .gitignore skips
git commit -m "Juice Shop v20.5.0 with a GitLab pipeline"
git remote add origin "https://$HOST/demo/juice-shop.git"
git push -u origin main
```

On `main`, the stages run in this order: tests and scanners, image build and push to Amazon ECR, deploy to the cluster, then DAST against the running app. Merge requests run only the tests and scanners. Wait for the `agent-image` job before you start an agent, because agents run in that image. For a real project, pin that image by its digest and protect the default branch, because `agent-config.yml` decides what runs in every agent job.

## Clean up

```bash
aws cloudformation delete-stack --stack-name gitlab-dap-eks
aws cloudformation wait stack-delete-complete --stack-name gitlab-dap-eks
aws cloudformation delete-stack --stack-name gitlab-dap
```

## Tested on 30 and 31 December 2026, us-east-2

- Both stacks created, with GitLab 19.7.0, Kubernetes 1.37 and runner chart 0.96.0
- Both models answer through the gateway; two other models are refused by IAM
- New project `orders-api`, agents on Claude Sonnet 4.6: pipeline fix, automatic review of two merge requests, SAST fix, merge and clean rescan
- Juice Shop, agents on Claude Sonnet 4.6: code review, false positive check, SAST fix, CI Expert, Developer

## Rebuilt from zero on 31 December 2026, us-west-2

With only the article's commands, on stacks that were deleted afterwards:

- Both `aws cloudformation deploy` commands and the cleanup commands
- Gateway start order, sign-in page, both gateway checks
- All three EKS runners from the `add_runner` helper, and pipelines on them
- `demo/orders-api`: the first pipeline fails as described, and the report merge request passes its tests
- `proc_mount = "unmasked"`: GitLab's sandbox starts in a test job and refuses other websites

## Not tested

- The `v2` dependency scanning template. The Juice Shop runs used the older one, which GitLab has deprecated.
- The command for a changed IP address. It follows the AWS documentation.
- A full agent run inside the sandbox. The trial credits were used up.
- Part 3 and the agents on the rebuilt server, which had no licence. Those runs are from us-east-2.
- `scripts/connect-models.sh` in its current form. It repeats API calls that worked one by one.
- The interactive Session Manager step. The same checks ran as root through SSM Run Command.
- The `juice-shop` steps above as one script. The pipeline ran, but the project was first created by hand.
- Ergo beyond the connection check and one Developer run, which ended without a merge request

## Licence

[MIT](LICENSE)
