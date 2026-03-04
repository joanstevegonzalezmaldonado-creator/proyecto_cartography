# Cartography AWS Organization Deployment

Módulo Terraform para desplegar Cartography de manera organizacional en AWS, desde la cuenta pagadora (Management Account) hacia todas las cuentas miembro.

## 🎯 Objetivo

Visualizar el **"Blast Radius"** de un rol IAM comprometido:
- Identificar buckets S3, Lambdas y claves KMS alcanzables
- Analizar cadenas de `ASSUMES_ROLE`, `CAN_READ`, `CAN_INVOKE`, `CAN_DECRYPT`
- Aplicar SCPs o separar recursos para reducir el radio de impacto

## 🏗️ Arquitectura

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           AWS Organization                                   │
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │                    Management Account (Pagadora)                      │   │
│  │                                                                       │   │
│  │   ┌─────────────┐    ┌─────────────┐    ┌─────────────────────┐     │   │
│  │   │  Cartography│───▶│   Neo4j     │◀───│   Neo4j Bloom UI    │     │   │
│  │   │  (Fargate)  │    │  (Fargate)  │    │   (puerto 7474)     │     │   │
│  │   └─────────────┘    └─────────────┘    └─────────────────────┘     │   │
│  │          │                                                           │   │
│  │          │ AssumeRole                                                │   │
│  │          ▼                                                           │   │
│  │   ┌─────────────────────────────────────────────────────────────┐   │   │
│  │   │           CartographyOrgRole (Management)                    │   │   │
│  │   │   - sts:AssumeRole hacia cuentas miembro                     │   │   │
│  │   │   - ReadOnly en Management Account                           │   │   │
│  │   └─────────────────────────────────────────────────────────────┘   │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                    │                                        │
│         ┌──────────────────────────┼──────────────────────────┐            │
│         │                          │                          │            │
│         ▼                          ▼                          ▼            │
│  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐        │
│  │ Member Account 1│    │ Member Account 2│    │ Member Account N│        │
│  │                 │    │                 │    │                 │        │
│  │ CartographyRole │    │ CartographyRole │    │ CartographyRole │        │
│  │ (ReadOnly)      │    │ (ReadOnly)      │    │ (ReadOnly)      │        │
│  └─────────────────┘    └─────────────────┘    └─────────────────┘        │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

## 📁 Estructura del Módulo

```
terraform/
├── README.md                    # Esta documentación
├── main.tf                      # Módulo principal
├── variables.tf                 # Variables de entrada
├── outputs.tf                   # Outputs del módulo
├── terraform.tfvars.example     # Ejemplo de configuración
│
├── modules/
│   ├── management-account/      # Infraestructura en cuenta pagadora
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   ├── ecs.tf              # Cluster ECS + servicios
│   │   ├── neo4j.tf            # Servicio Neo4j en Fargate
│   │   ├── cartography.tf      # Tarea Cartography programada
│   │   ├── iam.tf              # Roles IAM para Cartography
│   │   ├── networking.tf       # VPC y Security Groups
│   │   ├── eventbridge.tf      # Ejecución programada
│   │   └── alb.tf              # Load Balancer para Neo4j UI
│   │
│   └── member-account/          # Rol en cuentas miembro (StackSet)
│       ├── main.tf
│       ├── variables.tf
│       ├── outputs.tf
│       └── iam.tf              # CartographyReadOnlyRole
│
└── examples/
    ├── simple/                  # Despliegue básico
    └── complete/                # Despliegue completo con todas las opciones
```

## 🚀 Quick Start

### 1. Clonar y configurar

```bash
cd cartography/terraform
cp terraform.tfvars.example terraform.tfvars
# Editar terraform.tfvars con tus valores
```

### 2. Desplegar en Management Account

```bash
terraform init
terraform plan
terraform apply
```

### 3. Desplegar StackSet en cuentas miembro

El módulo crea automáticamente un StackSet que despliega el rol `CartographyReadOnlyRole` en todas las cuentas de la organización.

## � Flujo de Análisis Automatizado

Cuando `enable_analysis_jobs = true`, el módulo ejecuta automáticamente:

1. **Cartography Sync** (cada 6 horas por defecto)
   - Escanea todas las cuentas de la organización
   - Carga datos de IAM, EC2, S3, Lambda, KMS, etc. en Neo4j

2. **Security Rules** (después del sync)
   - Ejecuta reglas de seguridad de Cartography
   - Identifica configuraciones inseguras

3. **Blast Radius Analysis** (después de las reglas)
   - Calcula `blast_radius_score` para cada rol IAM
   - Marca roles con `high_blast_radius = true` (score > 10)
   - Marca roles con `critical_blast_radius = true` (score > 25)
   - Identifica roles con `can_escalate_to_admin = true`

## 📊 Consultas de Blast Radius

Una vez desplegado, accede a Neo4j Browser en `https://<alb-dns>:7474` y ejecuta:

### 🎯 Ver Roles por Blast Radius Score

```cypher
// Top 20 roles con mayor blast radius
MATCH (r:AWSRole)
WHERE r.blast_radius_score IS NOT NULL
RETURN r.name, r.arn, r.blast_radius_score, 
       r.blast_radius_s3_count, r.blast_radius_kms_count,
       r.blast_radius_lambda_count, r.blast_radius_roles_count,
       r.high_blast_radius, r.critical_blast_radius
ORDER BY r.blast_radius_score DESC
LIMIT 20
```

### 🔴 Roles Críticos (Highest Risk)

```cypher
// Roles que pueden escalar a admin
MATCH (r:AWSRole)
WHERE r.can_escalate_to_admin = true
RETURN r.name, r.arn, r.blast_radius_score
ORDER BY r.blast_radius_score DESC
```

### 📈 Blast Radius de un Rol Específico

```cypher
// Visualizar todo lo que puede alcanzar un rol específico
MATCH p = (r:AWSRole {name:'YOUR_ROLE_NAME'})-[:STS_ASSUMEROLE_ALLOW*0..4]->()
RETURN p

// Con estadísticas detalladas
MATCH (r:AWSRole {name:'YOUR_ROLE_NAME'})
OPTIONAL MATCH (r)-[:STS_ASSUMEROLE_ALLOW*0..3]->(target:AWSRole)<-[:RESOURCE]-(resource)
RETURN r.name as role,
       count(DISTINCT CASE WHEN 'S3Bucket' IN labels(resource) THEN resource END) as s3_buckets,
       count(DISTINCT CASE WHEN 'KMSKey' IN labels(resource) THEN resource END) as kms_keys,
       count(DISTINCT CASE WHEN 'AWSLambda' IN labels(resource) THEN resource END) as lambdas,
       count(DISTINCT CASE WHEN 'DynamoDBTable' IN labels(resource) THEN resource END) as dynamodb_tables,
       count(DISTINCT target) as assumable_roles
```

### 🔗 Cadenas de Assume Role

```cypher
// Ver todas las cadenas de escalación
MATCH p = (r:AWSRole)-[:STS_ASSUMEROLE_ALLOW*1..4]->(target:AWSRole)
WHERE target.name =~ '(?i).*admin.*'
RETURN r.name as source_role, 
       length(p) as hops,
       [n IN nodes(p) | n.name] as role_chain
ORDER BY hops ASC
```

### 🪣 Buckets S3 Sensibles Alcanzables

```cypher
// Roles que pueden acceder a buckets de PII/backups
MATCH (r:AWSRole)-[:STS_ASSUMEROLE_ALLOW*0..3]->(intermediate:AWSRole)<-[:RESOURCE]-(b:S3Bucket)
WHERE b.name =~ '(?i).*(pii|backup|financial|sensitive|prod).*'
RETURN r.name as role, 
       collect(DISTINCT b.name) as sensitive_buckets,
       count(DISTINCT b) as bucket_count
ORDER BY bucket_count DESC
```

### 🔐 Claves KMS Alcanzables

```cypher
// Roles con acceso a muchas claves KMS
MATCH (r:AWSRole)-[:STS_ASSUMEROLE_ALLOW*0..3]->(intermediate:AWSRole)<-[:RESOURCE]-(k:KMSKey)
RETURN r.name as role, 
       count(DISTINCT k) as kms_keys,
       collect(DISTINCT k.key_id)[0..5] as sample_keys
ORDER BY kms_keys DESC
LIMIT 20
```

### 🌐 Análisis Cross-Account

```cypher
// Roles que pueden asumir roles en otras cuentas
MATCH (r:AWSRole)-[:STS_ASSUMEROLE_ALLOW]->(target:AWSRole)
WHERE r.arn CONTAINS '/123456789012/' 
  AND NOT target.arn CONTAINS '/123456789012/'
RETURN r.name as source_role,
       target.name as target_role,
       split(target.arn, ':')[4] as target_account
ORDER BY r.name
```

### 📊 Dashboard Summary

```cypher
// Resumen ejecutivo del blast radius
MATCH (r:AWSRole)
WHERE r.blast_radius_score IS NOT NULL
RETURN 
  count(r) as total_analyzed_roles,
  sum(CASE WHEN r.critical_blast_radius THEN 1 ELSE 0 END) as critical_roles,
  sum(CASE WHEN r.high_blast_radius THEN 1 ELSE 0 END) as high_risk_roles,
  sum(CASE WHEN r.can_escalate_to_admin THEN 1 ELSE 0 END) as can_escalate_to_admin,
  avg(r.blast_radius_score) as avg_blast_radius_score,
  max(r.blast_radius_score) as max_blast_radius_score
```

## ⚙️ Variables

| Variable | Descripción | Default |
|----------|-------------|---------|
| `region` | Región AWS | `us-east-1` |
| `organization_id` | ID de la organización AWS | - |
| `management_account_id` | ID de la cuenta pagadora | - |
| `neo4j_password` | Password para Neo4j | - |
| `schedule_expression` | Frecuencia de sync | `rate(6 hours)` |
| `cartography_version` | Versión de Cartography | `latest` |
| `vpc_cidr` | CIDR para VPC | `10.0.0.0/16` |

## 🔐 Permisos IAM

### Cuenta Management (Pagadora)

- `CartographyTaskRole`: Rol usado por la tarea ECS
- `CartographyExecutionRole`: Rol de ejecución ECS
- `CartographyOrgRole`: Rol para asumir roles en cuentas miembro

### Cuentas Miembro

- `CartographyReadOnlyRole`: Permite lectura de recursos AWS

## 📈 Observabilidad

- **CloudWatch Logs**: Logs de Cartography y Neo4j
- **StatsD**: Métricas de Cartography (opcional)
- **CloudWatch Alarms**: Alertas de errores de sync

## 🔧 Troubleshooting

### Error de conexión a Neo4j

```bash
# Verificar que Neo4j está corriendo
aws ecs describe-services --cluster cartography --services neo4j
```

### Sync no completa

```bash
# Ver logs de Cartography
aws logs tail /ecs/cartography --follow
```

## 📝 License

Apache 2.0 - Ver [LICENSE](../LICENSE)
