# Space9 Student Management Dashboard: Dockerized Three-Tier App with CI/CD and Terraform

A student management web application (**Frontend + Backend API + PostgreSQL**) packaged as Docker images, built and published automatically with **GitHub Actions** to **Docker Hub**, and deployed on an **AWS EC2** server created with **Terraform**.

> **Key idea:** Build once, publish versioned images, pull them on any server, and run. No application source code or Dockerfiles are needed on the deployment server.

## Architecture

![Architecture](architecture/architecture.png)

## Features

- Add, update, view, and delete student records
- Data stored in PostgreSQL with a persistent Docker volume
- Frontend API URL set at runtime with an environment variable
- Every image tagged with its Git commit ID for traceability

## Deployment Flow

```text
GitHub (push to main)
   |
   v
GitHub Actions  -->  Build Docker Images
   |
   v
Push Images to Docker Hub (tag: dev-<git-commit-id>)
   |
   v
Terraform creates the AWS EC2 server
   |
   v
Pull Images on EC2  -->  Run PostgreSQL -> Backend -> Frontend
   |
   v
Access the Dashboard
```

## Tech Stack

- **Containers:** Docker, Docker Compose, Docker Network, Docker Volume
- **CI/CD:** GitHub Actions
- **Registry:** Docker Hub
- **Infrastructure as Code:** Terraform
- **Cloud:** AWS (VPC, Subnet, Internet Gateway, Security Group, EC2)
- **Frontend:** HTML, CSS, JavaScript served by Nginx
- **Backend:** Python (Gunicorn)
- **Database:** PostgreSQL

## Screenshots

| Dashboard | Running Containers |
|---|---|
| ![Dashboard](screenshots/dashboard.png) | ![Containers](screenshots/docker-ps.png) |

| GitHub Actions | Docker Hub |
|---|---|
| ![Actions](screenshots/actions.png) | ![DockerHub](screenshots/dockerhub.png) |

## Project Structure

```text
three-tier-application/
├── .github/workflows/     # GitHub Actions: build & push Docker images
├── architecture/          # Architecture diagram
├── backend/               # Python API (app.py, requirements.txt, Dockerfile)
├── database/              # PostgreSQL image (create_table.sql, Dockerfile)
├── frontend/              # index.html, app.js, style.css, Dockerfile,
│                          #   docker-entrypoint.sh, config.template.js
├── screenshots/           # Screenshots used in this README
├── terraform/             # AWS infrastructure (VPC, Security Group, EC2)
├── docker-compose.yaml    # Run all three containers together
├── cmd.md                 # Docker commands
└── compose-cmd.md         # Docker Compose commands
```

## Infrastructure with Terraform

The `terraform/` folder creates:

- VPC, public subnet, Internet Gateway, and route table
- Security Group for SSH and the application ports
- EC2 instance (`t3.micro`, Amazon Linux) in `ap-south-1`
- A user data script that installs Docker, Git, and Python on first boot
- Outputs: server public IP and SSH command

Before running Terraform, create an EC2 key pair in the `ap-south-1` region and set its name (without `.pem`) as `key_name` in `main.tf`.

```bash
cd terraform
terraform init
terraform plan
terraform apply
```

Connect to the server:

```bash
ssh -i <your-key>.pem ec2-user@<EC2_PUBLIC_IP>
```

Delete everything when finished to avoid AWS charges:

```bash
terraform destroy
```

## CI/CD Pipeline (GitHub Actions)

The workflow in `.github/workflows/` runs on every push to `main` and can also be started manually.

1. Check out the source code
2. Set up Docker Buildx
3. Log in to Docker Hub using repository secrets
4. Generate the image tag from the Git commit ID: `dev-<GITHUB_SHA>`
5. Build and push the backend, frontend, and database images
6. Print the published image names

```text
sanketdaingade/my-webapp-backend:dev-<commit-id>
sanketdaingade/my-webapp-frontend:dev-<commit-id>
sanketdaingade/my-webapp-database:dev-<commit-id>
```

**Required repository secrets** (*Settings > Secrets and variables > Actions*):

| Secret | Value |
|---|---|
| `DOCKER_HUB_USERNAME` | Your Docker Hub username |
| `DOCKER_HUB_TOKEN` | A Docker Hub access token with Read & Write permission |

## Deploy on EC2 (Docker Hub images)

Replace `<GIT_COMMIT_ID>` with the full commit ID shown in the Docker Hub tag, `<YOUR_DB_PASSWORD>` with your own password, and `<EC2_PUBLIC_IP>` with the server IP.

```bash
docker network create mynetwork
docker volume create pgdata
IMAGE_TAG=dev-<GIT_COMMIT_ID>
```

**PostgreSQL**

```bash
docker run -d \
  --name my_postgres \
  --network mynetwork \
  --restart unless-stopped \
  -e POSTGRES_USER=admin \
  -e POSTGRES_PASSWORD=<YOUR_DB_PASSWORD> \
  -e POSTGRES_DB=mydatabase \
  -v pgdata:/var/lib/postgresql/data \
  sanketdaingade/my-webapp-database:$IMAGE_TAG

until docker exec my_postgres pg_isready -U admin -d mydatabase; do sleep 2; done
```

**Backend**

```bash
docker run -d \
  --name my-python-container \
  --network mynetwork \
  --restart unless-stopped \
  -e DB_HOST=my_postgres \
  -e DB_PORT=5432 \
  -e DB_NAME=mydatabase \
  -e DB_USERNAME=admin \
  -e DB_PASSWORD=<YOUR_DB_PASSWORD> \
  -e DB_SSLMODE=disable \
  -e CORS_ORIGINS="*" \
  -p 5000:5000 \
  sanketdaingade/my-webapp-backend:$IMAGE_TAG
```

**Frontend**

```bash
docker run -d \
  --name my-frontend-container \
  --network mynetwork \
  --restart unless-stopped \
  -e API_URL="http://<EC2_PUBLIC_IP>:5000" \
  -p 3000:80 \
  sanketdaingade/my-webapp-frontend:$IMAGE_TAG
```

**Verify**

```bash
docker ps
curl http://localhost:5000/ready
curl http://localhost:5000/students
```

Open the dashboard in a browser: `http://<EC2_PUBLIC_IP>:3000`

| Container | Image | Port |
|---|---|---|
| `my_postgres` | `my-webapp-database` | 5432 (internal) |
| `my-python-container` | `my-webapp-backend` | 5000 |
| `my-frontend-container` | `my-webapp-frontend` | 3000 (mapped to 80) |

> Make sure ports **3000** and **5000** are allowed in the EC2 Security Group. The browser calls the backend API directly on port 5000.

## Run Locally with Docker Compose

Create the environment files (they are not stored in this repository).

`database/.env`

```env
POSTGRES_USER=admin
POSTGRES_PASSWORD=<YOUR_DB_PASSWORD>
POSTGRES_DB=mydatabase
```

`backend/.env`

```env
DB_HOST=my_postgres
DB_PORT=5432
DB_NAME=mydatabase
DB_USERNAME=admin
DB_PASSWORD=<YOUR_DB_PASSWORD>
DB_SSLMODE=disable
CORS_ORIGINS=*
```

Start everything:

```bash
docker compose up -d --build
docker compose ps
```

The PostgreSQL service has a health check, and the backend starts only after the database is ready. Open `http://localhost:3000`.

> **Warning:** `docker compose down -v` deletes the `pgdata` volume and all database records. Use `docker compose down` to keep your data.

## Useful Commands

```bash
docker logs -f my-python-container
docker exec -it my_postgres psql -U admin -d mydatabase
docker exec my-frontend-container cat /usr/share/nginx/html/config.js
docker network inspect mynetwork
docker rm -f my-frontend-container my-python-container my_postgres
```

## What I Learned

- Building versioned Docker images and publishing them with GitHub Actions
- Using Docker Hub as an image registry with access tokens and repository secrets
- Connecting containers with a custom Docker network and persisting data with volumes
- Passing configuration at runtime with environment variables
- Provisioning AWS infrastructure (VPC, Security Group, EC2) with Terraform
- Deploying and troubleshooting a multi-container application on EC2

## Author

**Sanket Daingade**
[LinkedIn](https://www.linkedin.com/in/sanketdaingade/) | [GitHub](https://github.com/sanketdaingade)