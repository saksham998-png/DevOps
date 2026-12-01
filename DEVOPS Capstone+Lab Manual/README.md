# BookShelf - DevOps Capstone Project

DevOps capstone project (ENSP411). The app is a small library system for our college,
called **BookShelf**. You can add books, issue a book to a student and return it. The app itself is
kept simple on purpose. Most of the work is in the DevOps side: CI/CD, Docker, Kubernetes,
Terraform, Ansible, monitoring, logging, security scans and blue-green deployment.

**Student:** Saksham Kumar (2301730151)

## Tools used

| Area | Tool |
|------|------|
| Version control | Git + GitHub |
| App | Python 3.12, Flask, PostgreSQL |
| CI/CD | Jenkins (Jenkinsfile) + GitHub Actions (CI only) |
| Containers | Docker (multi-stage build), Docker Compose |
| Orchestration | Kubernetes (minikube locally, k3s on AWS) |
| Infrastructure as code | Terraform (AWS EC2 + S3) |
| Configuration management | Ansible |
| Monitoring | Prometheus + Grafana + Alertmanager |
| Logging | Loki + Promtail |
| Security | gitleaks, bandit, pip-audit, trivy |
| Deployment strategy | Blue-green with manual approval and automatic rollback |

## Folder structure

```
.
├── app/                  flask app, html template, seed data, unit tests
├── k8s/                  kubernetes manifests (namespace, db, blue + green deployments, services, hpa, backups)
├── monitoring/           prometheus config, alert rules, grafana dashboard, helm values
├── logging/              loki / promtail config
├── terraform/            AWS infrastructure (EC2 server + S3 backup bucket)
├── ansible/              playbook to install docker, k3s, helm, jenkins, trivy on the server
├── scripts/              deploy, switch, rollback, smoke test, backup, restore, load test
├── sample-data/          sample requests, test report, security reports, app logs
├── docs/                 capstone report, diagrams, screenshots
├── .github/workflows/    github actions CI
├── Dockerfile
├── docker-compose.yml
└── Jenkinsfile
```

## API

| Method | URL | What it does |
|--------|-----|--------------|
| GET | `/` | html page with all books |
| GET | `/health` | liveness check |
| GET | `/ready` | readiness check (also checks database) |
| GET | `/version` | shows version and colour (blue/green) |
| GET | `/metrics` | prometheus metrics |
| GET | `/api/books` | list books |
| POST | `/api/books` | add book `{"title": "...", "author": "..."}` |
| GET | `/api/books/<id>` | get one book |
| DELETE | `/api/books/<id>` | delete book |
| POST | `/api/books/<id>/issue` | issue book `{"student": "..."}` |
| POST | `/api/books/<id>/return` | return book |

---

## How to run

### 1. Run the app locally (no docker)

```bash
cd app
python -m venv venv
venv\Scripts\activate          # windows
# source venv/bin/activate     # linux / mac
pip install -r requirements-dev.txt
python app.py                  # opens on http://localhost:5000 (uses sqlite)
```

Run the tests from the project root:

```bash
pytest -v --cov=app
flake8 --max-line-length=120 app --exclude=app/tests
```

### 2. Run everything with Docker Compose

This starts the app, postgres, prometheus, grafana, loki and promtail.

```bash
cp .env.example .env
docker compose up -d --build
docker compose ps
```

- App: http://localhost:5000
- Prometheus: http://localhost:9090
- Grafana: http://localhost:3000 (admin / password from .env) - dashboard "BookShelf Overview"

Stop: `docker compose down`  (add `-v` to delete the database volume too)

### 3. Deploy on Kubernetes (minikube)

Needs: minikube, kubectl, helm.

```bash
# build the image inside minikube so no registry is needed
minikube start --cpus=4 --memory=6g --cni=calico
eval $(minikube docker-env)          # powershell: minikube docker-env | Invoke-Expression
docker build --build-arg APP_VERSION=v1 -t yourdockerhubuser/bookshelf:v1 .

# monitoring, logging, namespace, secret and all manifests
./scripts/setup_minikube.sh

kubectl -n bookshelf get all
```

Open the app: `minikube service bookshelf -n bookshelf --url`

Grafana is on `http://<minikube-ip>:32000` (admin / admin123). The setup script loads the
"BookShelf Overview" dashboard automatically.

### 4. Blue-green deployment

Both colours run all the time. The `bookshelf` service sends users to one colour, the
`bookshelf-preview` service points at the other one for testing.

```bash
# make a new version
docker build --build-arg APP_VERSION=v2 -t yourdockerhubuser/bookshelf:v2 .

./scripts/deploy.sh yourdockerhubuser/bookshelf:v2          # goes to the idle colour
./scripts/smoke_test.sh http://$(minikube ip):30081         # test on preview
./scripts/switch.sh                                         # move live traffic
curl http://$(minikube ip):30080/version                    # now shows v2
```

If something is wrong after the switch:

```bash
./scripts/rollback.sh     # traffic goes back to the old colour in a few seconds
```

### 5. Backup and restore

A CronJob (`k8s/08-backup-cronjob.yaml`) runs `pg_dump` every night at 1 AM and keeps 7 copies.
To do it by hand:

```bash
./scripts/backup.sh                                  # saves backups/bookshelf-<date>.sql
./scripts/restore.sh backups/bookshelf-<date>.sql    # restores it
kubectl -n bookshelf create job manual-backup --from=cronjob/db-backup   # run the cronjob now
```

### 6. Autoscaling test

```bash
./scripts/load_test.sh                 # terminal 1
kubectl -n bookshelf get hpa -w        # terminal 2, replicas go up from 2 towards 5
```

### 7. Cloud setup (AWS) with Terraform + Ansible

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars     # put your key pair name and your IP
terraform init
terraform validate
terraform plan
terraform apply
terraform output

cd ../ansible
cp inventory.ini.example inventory.ini           # put the server IP from terraform output
ansible -i inventory.ini all -m ping
ansible-playbook -i inventory.ini setup-server.yml --check   # dry run
ansible-playbook -i inventory.ini setup-server.yml
```

After that, open Jenkins at `http://<server-ip>:8080`. To delete everything: `terraform destroy`.

### 8. Jenkins pipeline setup

1. Install plugins: Pipeline, Git, Credentials Binding, JUnit, Mailer (for the `mail` step, set SMTP in Manage Jenkins > System), Timestamper, Workspace Cleanup.
2. Add credentials:
   - `dockerhub` - username + password (Docker Hub access token)
   - `kubeconfig` - secret file (`/var/lib/jenkins/kubeconfig` from ansible)
3. New item -> Multibranch Pipeline -> GitHub repo URL -> Jenkinsfile is picked up automatically.
4. In GitHub repo settings add a webhook: `http://<server-ip>:8080/github-webhook/`.
5. Change `IMAGE_NAME` in the Jenkinsfile to your Docker Hub username.

Pipeline stages:

```
Checkout -> Install -> Lint + Unit Tests (parallel) -> Security Scans (parallel)
-> Build Image -> Trivy Image Scan -> Push -> Deploy to idle colour -> Smoke Test
-> Manual Approval -> Switch Traffic -> Verify (auto rollback if it fails)
```

## Security

- **gitleaks** checks every commit for passwords / keys.
- **bandit** checks the python code (SAST).
- **pip-audit** checks the python packages for known CVEs. It found a CVE in flask 3.1.2,
  fixed by upgrading to 3.1.3 (see `sample-data/security/`).
- **trivy** scans the docker image and the k8s / terraform / Dockerfile config.
- Container runs as a non-root user (uid 1001) with read only root filesystem and all capabilities dropped.
- DB password is a Kubernetes Secret created from the command line, never committed.
- NetworkPolicy: only the app pods and the backup job can talk to postgres.
- AWS security group only allows my IP, EBS volume and S3 bucket are encrypted, S3 is not public.

## Monitoring and alerts

Grafana dashboard (`monitoring/grafana/bookshelf-dashboard.json`) has 8 panels: app up, books issued,
error rate, total requests, requests per second, p95 latency, status codes and error logs from Loki.

Alerts (`monitoring/alert-rules.yml`):

| Alert | Condition | Severity |
|-------|-----------|----------|
| BookshelfDown | app not reachable for 1 min | critical |
| HighErrorRate | more than 5% 5xx for 5 min | critical |
| HighLatency | p95 above 500 ms for 5 min | warning |
| PodRestarting | more than 3 restarts in 15 min | warning |

Useful log queries in Grafana (Loki):

```
{app="bookshelf"} | json | level="ERROR"
{app="bookshelf"} | json | msg="book issued"
{app="bookshelf"} | json | status >= 500
```

## Sample data and logs

- `app/data/books.json` - books loaded on first start
- `sample-data/sample-requests.sh` - curl commands for all APIs
- `sample-data/api-responses.txt` - output of those calls
- `sample-data/logs/app.log` - json logs written by the app
- `sample-data/metrics-sample.txt` - part of the /metrics output
- `sample-data/test-report.txt`, `lint-report.txt` - test and lint results
- `sample-data/security/` - bandit and pip-audit before and after the fix
