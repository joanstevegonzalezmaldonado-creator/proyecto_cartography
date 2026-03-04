# Cartography Blast Radius - Architecture Diagram

## 📊 Diagram File

The architecture diagram has been created at: `architecture-diagram.drawio`

### How to Open

1. **Draw.io Desktop App**: Open the file directly
2. **diagrams.net (web)**: Go to https://app.diagrams.net → File → Open from → Device
3. **VS Code**: Install "Draw.io Integration" extension

### Diagram Contents

```
┌─────────────────────────────────────────────────────────────────────────────────────────┐
│                              AWS Organization (o-xxxxxxxxxx)                             │
│                                                                                          │
│  ┌────────────────────────────────────────────┐  ┌─────────────────────────────────────┐│
│  │     Management Account (Payer)              │  │     Member Accounts (via StackSet)  ││
│  │                                             │  │                                     ││
│  │  ┌─────────────────────────────────────┐   │  │  ┌─────────────────────────────┐   ││
│  │  │            VPC (10.0.0.0/16)        │   │  │  │  Production Account          │   ││
│  │  │                                      │   │  │  │  ┌─────────────────────┐    │   ││
│  │  │  ┌──────────────────────────────┐   │   │  │  │  │CartographyReadOnly  │    │   ││
│  │  │  │    Public Subnet             │   │   │  │  │  │       Role          │◄───┼───┼┐│
│  │  │  │  ┌─────┐ ┌─────┐ ┌─────┐    │   │   │  │  │  └─────────────────────┘    │   │││
│  │  │  │  │ ALB │ │ NAT │ │ IGW │    │   │   │  │  │  EC2 S3 Lambda IAM KMS      │   │││
│  │  │  │  └──┬──┘ └─────┘ └─────┘    │   │   │  │  └─────────────────────────────┘   │││
│  │  │  └─────┼────────────────────────┘   │   │  │                                     │││
│  │  │        │                             │   │  │  ┌─────────────────────────────┐   │││
│  │  │  ┌─────┼────────────────────────────┐│  │  │  │  Development Account         │   │││
│  │  │  │     │    Private Subnet          ││  │  │  │  ┌─────────────────────┐    │   │││
│  │  │  │     ▼                            ││  │  │  │  │CartographyReadOnly  │    │   │││
│  │  │  │  ┌─────────────────────────────┐ ││  │  │  │  │       Role          │◄───┼───┼┤│
│  │  │  │  │    ECS Cluster (Fargate)    │ ││  │  │  │  └─────────────────────┘    │   │││
│  │  │  │  │                             │ ││  │  │  │  EC2 S3 Lambda IAM          │   │││
│  │  │  │  │  ┌─────────────────────┐   │ ││  │  │  └─────────────────────────────┘   │││
│  │  │  │  │  │    Neo4j Service    │   │ ││  │  │                                     │││
│  │  │  │  │  │  (5.15 + GDS/APOC)  │   │ ││  │  │  ┌─────────────────────────────┐   │││
│  │  │  │  │  └─────────┬───────────┘   │ ││  │  │  │  Account N                   │   │││
│  │  │  │  │            │Bolt :7687     │ ││  │  │  │  ┌─────────────────────┐    │   │││
│  │  │  │  │  ┌─────────┴───────────┐   │ ││  │  │  │  │CartographyReadOnly  │    │   │││
│  │  │  │  │  │  Cartography Sync   │───┼─┼┼──┼──┼──┼──│       Role          │◄───┼───┼┘│
│  │  │  │  │  │  (Scheduled Task)   │   │ ││  │  │  │  └─────────────────────┘    │   │ │
│  │  │  │  │  └─────────┬───────────┘   │ ││  │  │  └─────────────────────────────┘   │ │
│  │  │  │  │            │After Sync     │ ││  │  │                                     │ │
│  │  │  │  │  ┌─────────▼───────────┐   │ ││  │  │  ┌─────────────────────────────┐   │ │
│  │  │  │  │  │  Security Rules     │   │ ││  │  │  │   CloudFormation StackSet   │   │ │
│  │  │  │  │  │  (Event Triggered)  │   │ ││  │  │  │   (SERVICE_MANAGED)         │   │ │
│  │  │  │  │  └─────────┬───────────┘   │ ││  │  │  │   Auto-deploys roles to     │   │ │
│  │  │  │  │            │After Rules    │ ││  │  │  │   all target OUs            │   │ │
│  │  │  │  │  ┌─────────▼───────────┐   │ ││  │  │  └─────────────────────────────┘   │ │
│  │  │  │  │  │  Blast Radius       │   │ ││  │  │                                     │ │
│  │  │  │  │  │  Analysis Task      │   │ ││  │  │  ┌─────────────────────────────┐   │ │
│  │  │  │  │  │  (Event Triggered)  │   │ ││  │  │  │  Neo4j Graph Visualization  │   │ │
│  │  │  │  │  └─────────────────────┘   │ ││  │  │  │  ┌───┐ ASSUMES ┌───┐        │   │ │
│  │  │  │  └─────────────────────────────┘ ││  │  │  │  │Role├───────►│Role│       │   │ │
│  │  │  │                                   ││  │  │  │  └───┘        └─┬─┘        │   │ │
│  │  │  │  ┌────┐ ┌───────┐ ┌───────────┐  ││  │  │  │       CAN_READ  │ DECRYPT  │   │ │
│  │  │  │  │EFS │ │Secrets│ │EventBridge│  ││  │  │  │            ┌────▼────┐     │   │ │
│  │  │  │  │    │ │Manager│ │rate(6h)   │  ││  │  │  │            │S3│KMS│λ│     │   │ │
│  │  │  │  └────┘ └───────┘ └───────────┘  ││  │  │  │            └─────────┘     │   │ │
│  │  │  │                                   ││  │  │  └─────────────────────────────┘   │ │
│  │  │  │  ┌─────────┐ ┌───────────────┐   ││  │  │                                     │ │
│  │  │  │  │CloudWatch│ │IAM Task Role │   ││  │  └─────────────────────────────────────┘ │
│  │  │  │  │Logs/Dash │ │AssumeRole *  │───┼┼──┘                                          │
│  │  │  │  └─────────┘ └───────────────┘   ││                                             │
│  │  │  └───────────────────────────────────┘│                                             │
│  │  └──────────────────────────────────────┘│                                             │
│  └──────────────────────────────────────────┘                                             │
└─────────────────────────────────────────────────────────────────────────────────────────────┘

              ┌─────────────────────┐
              │  Security Team      │
              │  (Neo4j Browser UI) │
              └──────────┬──────────┘
                         │ HTTPS :443
                         ▼
                    ┌─────────┐
                    │   ALB   │
                    └────┬────┘
                         │ :7474
                         ▼
                    ┌─────────┐
                    │  Neo4j  │
                    └─────────┘
```

## 🔄 Data Flow

1. **EventBridge** triggers Cartography sync every 6 hours
2. **Cartography** assumes `CartographyReadOnlyRole` in each member account
3. **Cartography** reads AWS resources (IAM, EC2, S3, Lambda, KMS, etc.)
4. **Cartography** loads data into **Neo4j** graph database
5. After sync completes, **Security Rules** task runs automatically
6. After rules complete, **Blast Radius Analysis** calculates risk scores
7. **Security Team** accesses **Neo4j Browser** via ALB to visualize blast radius

## 📋 Components

| Component | Description |
|-----------|-------------|
| **ECS Cluster** | Fargate-based cluster hosting all containers |
| **Neo4j Service** | Graph database (community + GDS + APOC) |
| **Cartography Task** | Scheduled sync of AWS resources |
| **Security Rules Task** | Event-triggered security analysis |
| **Blast Radius Task** | Calculates IAM risk scores |
| **EFS** | Persistent storage for Neo4j data |
| **Secrets Manager** | Secure storage for Neo4j credentials |
| **EventBridge** | Scheduling and event routing |
| **CloudWatch** | Logs, metrics, dashboards, alarms |
| **ALB** | Optional public access to Neo4j UI |
| **StackSet** | Automated role deployment to member accounts |

## 🏷️ Legend

| Arrow Style | Meaning |
|-------------|---------|
| **Red solid (thick)** | Cross-account AssumeRole |
| **Blue solid** | Bolt connection (7687) |
| **Orange dashed** | Event-triggered task chain |
| **Red dashed** | StackSet deployment |
| **Green solid** | EFS mount |
| **Pink solid** | EventBridge trigger |
