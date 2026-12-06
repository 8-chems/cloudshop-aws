# Architecture diagrams

All diagrams are Mermaid: GitHub, GitLab and most Markdown viewers render them natively.

## 1. Runtime architecture (one EC2 host)

```mermaid
flowchart LR
    user([Browser]) -- "HTTP :80 / HTTPS :443" --> sg{{Security group<br/>80, 443 only}}
    sg --> nginx
    subgraph EC2["EC2 instance (Docker Compose, network app_net)"]
        nginx["Nginx<br/>reverse proxy"]
        fe["Next.js<br/>:3000"]
        api["FastAPI<br/>:8000"]
        st["Streamlit<br/>:8501"]
        pg[("PostgreSQL 16<br/>:5432<br/>volume pgdata")]
        nginx -- "/" --> fe
        nginx -- "/api/" --> api
        nginx -- "/dashboard/" --> st
        api --> pg
        st --> pg
    end
    fe -. "fetch('/api/...')<br/>(browser → Nginx)" .-> nginx
```

## 2. Entity-relationship diagram

```mermaid
erDiagram
    categories ||--o{ products : "has"
    customers  ||--o{ orders : "places"
    orders     ||--|{ order_items : "contains"
    products   ||--o{ order_items : "sold as"

    categories {
        int id PK
        string name UK
        text description
    }
    customers {
        int id PK
        string first_name
        string last_name
        string email UK
        string phone
        string country
        timestamptz created_at
    }
    products {
        int id PK
        string name
        string sku UK
        numeric price
        int stock
        int category_id FK
        timestamptz created_at
    }
    orders {
        int id PK
        int customer_id FK
        string status
        numeric total_amount
        timestamptz created_at
    }
    order_items {
        int id PK
        int order_id FK
        int product_id FK
        int quantity
        numeric unit_price
    }
```

## 3. CI/CD sequence

```mermaid
sequenceDiagram
    actor Dev as Developer
    participant GH as GitHub (Actions)
    participant STS as AWS STS (OIDC)
    participant ECR as Amazon ECR
    participant S3 as S3 (deploy/)
    participant SSM as SSM Run Command
    participant EC2 as EC2 host

    Dev->>GH: git push main
    GH->>GH: CI: ruff, mypy, pytest, eslint, tsc, vitest, build, terraform validate, docker build
    GH->>STS: AssumeRoleWithWebIdentity (OIDC token)
    STS-->>GH: temporary credentials (1 h)
    GH->>ECR: push backend / frontend / dashboard (tag = commit SHA)
    GH->>S3: upload deploy bundle (compose files, nginx.conf, scripts)
    GH->>SSM: SendCommand(deploy.sh registry sha)
    SSM->>EC2: run script (no SSH, no open port)
    EC2->>S3: download bundle
    EC2->>ECR: docker pull (instance role)
    EC2->>EC2: docker compose up -d, health checks
    EC2-->>SSM: exit code + output
    GH->>SSM: poll result
    GH->>EC2: curl /api/health (public check)
```

## 4. AWS resources created by Terraform

```mermaid
flowchart TB
    subgraph bootstrap["terraform/bootstrap (local state)"]
        tfs[(S3: tfstate bucket)]
        oidc[GitHub OIDC provider]
    end
    subgraph env["terraform/environments/dev|prod (remote state)"]
        subgraph vpc["VPC 10.20.0.0/16 (no NAT)"]
            igw[Internet gateway]
            sub[Public subnet]
            sg[Security group]
            ec2[EC2 + EBS gp3 + Elastic IP]
        end
        iam[IAM: instance role + GitHub deploy role]
        ecr[(ECR: backend, frontend, dashboard)]
        s3[(S3: backups/ + deploy/)]
        mon[CloudWatch alarms + SNS + Budget]
    end
    oidc --> iam
    iam --> ec2
    ecr --> ec2
    s3 --> ec2
    mon --> ec2
```
