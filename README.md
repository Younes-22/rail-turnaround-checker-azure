# Rail Turnaround Checker: Azure Container Deployment

Rail Turnaround Checker is a DevOps portfolio project. It is a small web app, containerised and deployed to Azure Container Apps with Terraform and GitHub Actions.

A scheduler uploads a timetable CSV (or loads a sample with deliberate mistakes) and the app checks every station stop. Stops shorter than the station minimum are red, stops longer than the maximum are amber, and trips that start at the wrong station are flagged. Minimum and maximum times can be edited per station, a delay shows its knock-on effect, and timetables and rules can be saved to a database. All data is made up.

The project focuses on Infrastructure as Code, secure CI/CD, least-privilege access, private networking, secrets management and repeatable teardown.

## Architecture

```mermaid
flowchart LR
    Dev([Developer]) -->|pull request, merge| GH[GitHub]
    GH --> GA[GitHub Actions]
    GA -->|OIDC, no stored secrets| Entra[Microsoft Entra ID]

    User([User's browser]) -->|HTTPS| App

    subgraph Azure
        subgraph State[rg-rtc-tfstate]
            Store[(Storage account<br/>Terraform state)]
        end
        subgraph Prod[rg-rtc-prod]
            ACR[Container Registry]
            KV[Key Vault]
            Log[Log Analytics<br/>and restart alert]
            subgraph VNet[Virtual network]
                subgraph AppSubnet[snet-app]
                    App[Container App]
                end
                subgraph DbSubnet[snet-db: private only]
                    DB[(PostgreSQL)]
                end
            end
        end
    end

    GA -->|push image| ACR
    GA -->|terraform plan and apply| Store
    ACR -->|pull image, managed identity| App
    KV -->|database password, managed identity| App
    App -->|port 5432, private DNS| DB
    App -->|logs| Log
```

Traffic comes in over HTTPS to the Container App. The database has no public address and is only reachable from inside the virtual network. Terraform builds the infrastructure, and GitHub Actions builds, scans and publishes versioned images and deploys them.

## What I Built

- **Application:** a FastAPI service that serves the page and a JSON API. The checking rules are plain Python with tests. Saving to PostgreSQL is optional, so the app still works with no database.
- **Containerisation:** a multi-stage Dockerfile on `python:3.12-slim`. The app runs as a non-root user on port 8000 and has a health check.
- **Azure infrastructure:** resource group, virtual network with an app subnet and a database subnet, Container Registry, Container Apps environment and app, Log Analytics, Key Vault, and PostgreSQL Flexible Server with private access only.
- **Infrastructure as Code:** Terraform with a separate bootstrap configuration, a flat root configuration and reusable modules for `network`, `monitoring`, `container_app`, `keyvault` and `database`.
- **CI/CD:** GitHub Actions workflows to build and push images, deploy infrastructure with an approval step, and tear the application down.
- **Secure authentication:** GitHub OIDC with separate Azure identities for planning and deploying. The app uses its own managed identity to pull images and read secrets.
- **Remote state:** Terraform state in Azure Storage with versioning, soft delete and Azure AD authentication, so there are no storage keys.
- **Observability:** container logs in Log Analytics, and one alert that emails when the app restarts.

## CI/CD Workflow

Three GitHub Actions workflows manage the lifecycle.

### 1. Build and Push

Triggered by changes to `app/` on `main`, or manually.

- Signs in to Azure using GitHub OIDC.
- Builds the Docker image for `linux/amd64`.
- Scans the image with Trivy and fails on high or critical vulnerabilities.
- Tags the image with the Git commit SHA.
- Pushes the image to Azure Container Registry.

### 2. Terraform Deploy

Runs after a successful image build, after a change to `terraform/` on `main` (excluding the bootstrap), or manually.

- **Plan job:** works out which image tag to deploy, checks formatting, validates, creates a plan and shows it in the run summary.
- **Apply job:** waits for manual approval in the `prod` GitHub environment, then applies the saved plan.
- Rolls the new image out to the container app, since Terraform deliberately ignores the image.
- Checks the application's `/health` endpoint, retrying while the app starts.

### 3. Destroy

Manually triggered. It needs the word `destroy` typed in and approval in the `prod` environment. It removes everything the main Terraform configuration manages: the network, logging, Key Vault, database and the container app.

The bootstrap resources (resource group, registry, identities and Terraform state) are managed separately, so the application can be rebuilt without recreating the CI/CD foundation.

## Security and Engineering Decisions

- **OIDC instead of stored credentials:** GitHub Actions signs in without any long-lived Azure secret. The sign-in rules include the numeric repository ID, so a deleted and re-created repo of the same name cannot sign in.
- **Separate identities:** one read-only identity for planning and one for deploying, each with only the roles it needs, limited to one resource group.
- **No role assignments from the pipeline:** the app's roles and the Key Vault roles are created in the bootstrap, so the pipeline never needs permission to grant access.
- **Managed identity for the app:** it pulls images with `AcrPull` and reads secrets with `Key Vault Secrets User`. There are no registry passwords, and the registry's admin user is off.
- **Secrets in Key Vault:** Terraform generates the database password and stores it in Key Vault. The container app reads it through a Key Vault reference.
- **Private database:** PostgreSQL has no public address. It lives in a delegated subnet, is reached by a private DNS name, and a network security group allows port 5432 only from the app subnet.
- **Immutable image tags:** commit SHAs identify each image, and the pipeline refuses `latest`.
- **Remote state:** stored separately from the application, with versioning and Azure AD authentication.
- **Pinned versions:** the Terraform provider versions are pinned and the lock files are committed.
- **Non-root container:** the app runs as an unprivileged user and the code is read-only to it.
- **Health probes:** Container Apps ignores the Dockerfile `HEALTHCHECK`, so liveness and readiness probes are defined on `/health`. The probe does not check the database, so a database outage does not restart the app.
- **Cost:** smallest sizes that work, the app scales to zero when idle, and the log workspace has a daily cap.

## What I Checked and What I Did Not

**Checked**
- 60 unit and API tests pass. The saving code was also run against a real PostgreSQL in a throwaway container, which caught a bug the in-memory tests could not.
- The container was built and run against that database, including a database outage. The saving endpoints returned a clear error and `/health` stayed healthy.
- The pipeline has run end to end: sign-in, plan, approval, apply, image rollout and health check.

**Not done yet**
- A database restore test (planned: restore to a new server, never over the live one).
- Testing that the restart alert actually fires.
- A pull request workflow that runs `terraform plan` with the read-only identity.
- Branch protection on `main`, and a scheduled drift check.
- The Terraform configuration scan with Trivy is switched off while its findings are reviewed.
- A custom domain.

## What I Would Add for Production

- Application Gateway with a web application firewall in front of the app.
- A private endpoint for Key Vault, and Key Vault purge protection.
- A network security group on the app subnet, from Microsoft's list of required rules.
- A separate database user limited to the app's tables (the app currently connects as the admin), and passwordless database login with the app's identity.
- Logins for users. Today anyone with the URL can save, so storage is capped.
- A database migration tool, and a second environment.

## Repository Structure

```
.
├── .github/
│   └── workflows/
│       ├── build-and-push.yml
│       ├── terraform.yml
│       └── destroy.yml
├── app/
│   ├── Dockerfile
│   ├── main.py
│   ├── rules.py
│   ├── db.py
│   ├── schemas.py
│   ├── data/
│   ├── static/
│   └── tests/
└── terraform/
    ├── bootstrap/
    ├── modules/
    │   ├── network/
    │   ├── monitoring/
    │   ├── container_app/
    │   ├── keyvault/
    │   └── database/
    ├── backend.tf
    ├── main.tf
    ├── providers.tf
    ├── variables.tf
    ├── versions.tf
    └── outputs.tf
```

## Setup and Deployment

### Prerequisites

- An Azure subscription where you have the Owner role.
- Azure CLI, Terraform 1.9 or newer, Docker and Git installed.
- A GitHub repository with Actions enabled.

### 1. Clone the Repository

```bash
git clone <repository-url>
cd <repository-directory>
az login
```

### 2. Register Azure Resource Providers

A new subscription has most service namespaces switched off. Register the ones the project uses once:

```bash
for ns in Microsoft.Storage Microsoft.App Microsoft.ContainerRegistry \
          Microsoft.OperationalInsights Microsoft.Network Microsoft.DBforPostgreSQL \
          Microsoft.KeyVault Microsoft.ManagedIdentity Microsoft.Insights; do
  az provider register --namespace $ns
done
```

### 3. Run the Bootstrap

The bootstrap creates the Terraform state storage, the app resource group, the registry, the app's identity and the GitHub sign-in identities. It is run once, by hand.

Copy `terraform/bootstrap/terraform.tfvars.example` to `terraform.tfvars` and fill it in (subscription ID, GitHub owner and repository, and their numeric IDs).

Its state starts local, because the storage account does not exist yet. On a fresh subscription, move `terraform/bootstrap/backend.tf` aside for the first run:

```bash
cd terraform/bootstrap
terraform init
terraform plan
terraform apply
```

Then put `backend.tf` back, update the storage account name in it from the outputs, and move the state into Azure:

```bash
terraform init -migrate-state
```

### 4. Point the Main Configuration at the State

Update `terraform/backend.tf` with the resource group and storage account names from the bootstrap outputs.

### 5. Configure GitHub

Under **Settings → Secrets and variables → Actions**, add these repository variables:

| Variable | Value |
|---|---|
| `AZURE_DEPLOY_CLIENT_ID` | `github_deploy_client_id` bootstrap output |
| `AZURE_TENANT_ID` | `tenant_id` bootstrap output |
| `AZURE_SUBSCRIPTION_ID` | your subscription ID |
| `ACR_NAME` | `registry_name` bootstrap output |

Add one repository secret:

| Secret | Value |
|---|---|
| `ALERT_EMAIL` | address the restart alert emails |

Under **Settings → Environments**, create an environment named `prod` and add yourself as a required reviewer.

### 6. Run the App Locally (optional)

```bash
cd app
pip install -r requirements-dev.txt
python -m pytest
docker build -t rtc-local .
docker run -p 8000:8000 rtc-local
```

Without any `DATABASE_*` settings the app runs with saving switched off.

### 7. Deploy

Push to `main`. A change under `app/` builds and pushes an image, and the deploy workflow follows. Check the plan in the run summary, then approve the apply in GitHub. You can also run either workflow by hand from the Actions tab.

### 8. Validate

- Open the app address from the Terraform output `app_url`. The first request after a quiet spell is slower, because the app scales to zero.
- `/health` should return `{"status": "ok"}`.
- Loading the sample timetable should show 2 red, 1 amber and 8 green.
- Check the GitHub Actions logs, the container app's log stream and Log Analytics to troubleshoot.

### 9. Destroy

Run the Destroy workflow when the application is no longer needed. Review what it removes before approving. The bootstrap resources and Terraform state are not removed by it. Remove them by hand last with `terraform destroy` in `terraform/bootstrap`.
