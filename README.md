# Travel checklist: infrastructure

Terraform for the AWS resources behind [travel-checklist-app](https://github.com/etheodoratou/travel-checklist-app): a private S3 bucket and a CloudFront distribution, in one environment called `test`.

## How a change reaches AWS

1. Create a branch, edit the `.tf` files and open a pull request.
2. GitHub Actions checks the code and shows a preview (`terraform plan`) in the run summary. Look for `destroy` and `must be replaced`.
3. Merge the pull request.
4. The pipeline waits for approval on the `test` environment, then applies the change.

The change is recalculated when it is applied, so avoid leaving a merged change waiting for long.

## AWS roles

| Role | Used by | Can do |
|---|---|---|
| `github-terraform-plan` | Pull requests in this repo | Read only |
| `github-terraform-apply` | Approved runs in this repo | Create, change and delete the site's S3 and CloudFront resources |
| `github-app-deploy` | The app repo's deploy job | Upload website files and clear the cache |

GitHub gets temporary credentials for these roles through OIDC. No AWS keys are stored.

## Folders

- `*.tf`: the website's infrastructure, changed only by the pipeline.
- `bootstrap/`: the state bucket, GitHub connection and roles. An administrator runs this by hand, so the pipeline cannot change its own permissions.

## Delete everything

Run the **Teardown** workflow from the Actions tab and approve it. This removes the website and its AWS resources, but keeps the state bucket and roles.
