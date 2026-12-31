# GitLab Duo agents on Amazon Bedrock

Companion code for the article "How AI Agents Automate Merge Reviews, Patch Vulnerabilities, and Accelerate Delivery: GitLab DAP on AWS".

Two CloudFormation stacks: self-managed GitLab with its own AI Gateway on Amazon EC2, and an Amazon EKS cluster for the runners. The agents use Claude Sonnet 4.6 and Amazon Ergo 1.0 on Amazon Bedrock.

![Architecture](images/gitlab-duo-agent-platform-amazon-bedrock-reference-architecture-1.png)

## What is here

| Path | Purpose |
|---|---|
| `cloudformation/gitlab-ai-gateway.yaml` | Network, GitLab, AI Gateway, Ergo proxy, first runner, roles, secrets |
| `cloudformation/eks.yaml` | EKS cluster, NAT gateway, ECR repository, release role |
| `demo/orders-api/` | The new project from Part 4 at its first commit, with both planted problems |
| `demo/orders-report.patch` | The change that automatic review checked, with its two planted bugs |
| `k8s/` | Namespaces, runner settings, the test application |
| `scripts/connect-models.sh` | Connects GitLab to the gateway and both models |
| `demo/juice-shop/` | Pipeline and agent settings to add to a copy of OWASP Juice Shop. Replace `ECR_REPOSITORY` in `agent-config.yml` with your `RepositoryUri` output, and set it as a CI/CD variable too |
| `diagrams/` | Editable Excalidraw architecture |

Follow the steps in the article, and run the commands from this folder. The stacks bill while they run, so delete them when you finish.

> **For learning only.** `demo/orders-api` contains an SQL injection on purpose, the report patch contains two bugs on purpose, and Juice Shop is insecure by design. Don't deploy them anywhere public.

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

- A full agent run inside the sandbox. The trial credits were used up.
- Part 3 and the agents on the rebuilt server, which had no licence. Those runs are from us-east-2.
- `scripts/connect-models.sh` in its current form. It repeats API calls that worked one by one.
- The interactive Session Manager step. The same checks ran as root through SSM Run Command.
- Ergo beyond the connection check and one Developer run, which ended without a merge request

## Licence

[MIT](LICENSE)
