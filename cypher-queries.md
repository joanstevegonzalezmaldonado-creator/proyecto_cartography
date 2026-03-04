# =============================================================================
# Cypher Queries for IAM Blast Radius Analysis
# 
# Use these queries in Neo4j Browser or Bloom after Cartography sync completes.
# =============================================================================

## Basic Blast Radius Queries

### 1. Shortest Path from Compromised Role to All Reachable Resources
```cypher
MATCH p = shortestPath(
  (r:AWSRole {name:'AppReaderProd'})-[:ASSUMES_ROLE|CAN_READ*..4]->(target)
) 
RETURN p
```

### 2. All Resources Reachable from a Role (by type)
```cypher
MATCH (r:AWSRole {name:'YOUR_ROLE_NAME'})-[:ASSUMES_ROLE|CAN_READ|CAN_INVOKE|CAN_DECRYPT*..4]->(target)
RETURN labels(target) as ResourceType, count(*) as Count
ORDER BY Count DESC
```

### 3. S3 Buckets Reachable from a Role
```cypher
MATCH p = (r:AWSRole)-[:ASSUMES_ROLE|CAN_READ*..3]->(b:S3Bucket)
WHERE r.name = 'AppReaderProd'
RETURN p
```

### 4. KMS Keys Reachable for Decryption
```cypher
MATCH p = (r:AWSRole {name:'AppReaderProd'})-[:ASSUMES_ROLE|CAN_DECRYPT*..3]->(k:KMSKey)
RETURN r.name as Role, k.id as KeyId, k.arn as KeyArn
```

### 5. Lambda Functions Invocable by a Role
```cypher
MATCH p = (r:AWSRole {name:'AppReaderProd'})-[:ASSUMES_ROLE|CAN_INVOKE*..3]->(l:AWSLambda)
RETURN r.name as Role, l.name as Lambda, l.arn as LambdaArn
```

---

## Privilege Escalation Detection

### 6. Roles that Can Assume Admin Roles
```cypher
MATCH (r:AWSRole)-[:STS_ASSUME_ROLE_ALLOW]->(admin:AWSRole)
WHERE admin.is_admin = true
RETURN r.name as Source, admin.name as AdminRole, r.arn as SourceArn
ORDER BY r.name
```

### 7. Roles with PassRole Permission (Potential Escalation)
```cypher
MATCH (r:AWSRole)-[rel:AWS_POLICY_PRINCIPAL]->(p:AWSPolicy)
WHERE p.statement CONTAINS 'iam:PassRole'
RETURN r.name, r.arn, p.name as PolicyName
```

### 8. Cross-Account Trust Relationships
```cypher
MATCH (r:AWSRole)-[:STS_ASSUME_ROLE_ALLOW]->(target:AWSRole)
WHERE r.account_id <> target.account_id
RETURN r.name as SourceRole, 
       r.account_id as SourceAccount,
       target.name as TargetRole,
       target.account_id as TargetAccount
ORDER BY r.account_id, target.account_id
```

---

## Sensitive Resource Access

### 9. Buckets with Sensitive Data Patterns
```cypher
MATCH (b:S3Bucket)
WHERE b.name CONTAINS 'pii' 
   OR b.name CONTAINS 'backup'
   OR b.name CONTAINS 'financial'
   OR b.name CONTAINS 'sensitive'
   OR b.name CONTAINS 'secrets'
   OR b.name CONTAINS 'credentials'
RETURN b.name, b.arn, b.region
ORDER BY b.name
```

### 10. Who Can Access Sensitive Buckets?
```cypher
MATCH p = (r:AWSRole)-[:ASSUMES_ROLE|CAN_READ*..3]->(b:S3Bucket)
WHERE b.name CONTAINS 'pii' 
   OR b.name CONTAINS 'backup'
   OR b.name CONTAINS 'financial'
RETURN r.name as Role, 
       collect(DISTINCT b.name) as SensitiveBuckets,
       count(DISTINCT b) as BucketCount
ORDER BY BucketCount DESC
```

---

## DynamoDB Access Analysis

### 11. DynamoDB Tables Readable by a Role
```cypher
MATCH p = (r:AWSRole {name:'AppReaderProd'})-[:ASSUMES_ROLE|READS_TABLE*..3]->(t:DynamoDBTable)
RETURN r.name as Role, t.name as TableName, t.arn as TableArn
```

### 12. Roles with Access to Multiple DynamoDB Tables
```cypher
MATCH (r:AWSRole)-[:ASSUMES_ROLE|READS_TABLE*..3]->(t:DynamoDBTable)
WITH r, count(DISTINCT t) as tableCount, collect(DISTINCT t.name) as tables
WHERE tableCount > 5
RETURN r.name as Role, tableCount as TableCount, tables[..5] as SampleTables
ORDER BY tableCount DESC
```

---

## Network Exposure Analysis

### 13. Internet-Exposed EC2 Instances
```cypher
MATCH (i:EC2Instance)-[:MEMBER_OF_EC2_SECURITY_GROUP]->(sg:EC2SecurityGroup)
WHERE sg.exposed_internet = true
RETURN i.id, i.name, i.publicipaddress, sg.name as SecurityGroup
```

### 14. Security Groups with 0.0.0.0/0 Access
```cypher
MATCH (sg:EC2SecurityGroup)
WHERE sg.exposed_internet = true
RETURN sg.name, sg.id, sg.region
```

---

## Organizational Analysis

### 15. Accounts with Most Assumable Roles
```cypher
MATCH (r:AWSRole)-[:STS_ASSUME_ROLE_ALLOW]->(target:AWSRole)
RETURN target.account_id as Account, 
       count(DISTINCT target) as AssumableRoles
ORDER BY AssumableRoles DESC
LIMIT 10
```

### 16. Role Trust Chain Length
```cypher
MATCH p = (start:AWSRole)-[:STS_ASSUME_ROLE_ALLOW*1..5]->(end:AWSRole)
RETURN start.name as StartRole,
       end.name as EndRole,
       length(p) as ChainLength,
       [n in nodes(p) | n.name] as RoleChain
ORDER BY ChainLength DESC
LIMIT 20
```

---

## Compliance & Security Checks

### 17. Roles Without MFA Requirement
```cypher
MATCH (r:AWSRole)
WHERE r.assume_role_policy_document IS NOT NULL
  AND NOT r.assume_role_policy_document CONTAINS 'aws:MultiFactorAuth'
RETURN r.name, r.arn
ORDER BY r.name
```

### 18. Admin Roles Summary
```cypher
MATCH (r:AWSRole)
WHERE r.is_admin = true
RETURN r.name, r.arn, r.account_id
ORDER BY r.account_id, r.name
```

### 19. Unused Roles (Last Used > 90 days)
```cypher
MATCH (r:AWSRole)
WHERE r.last_used IS NOT NULL 
  AND datetime(r.last_used) < datetime() - duration('P90D')
RETURN r.name, r.arn, r.last_used
ORDER BY r.last_used ASC
```

---

## Blast Radius Score Calculation

### 20. Calculate Risk Score for Roles
```cypher
MATCH (r:AWSRole)
OPTIONAL MATCH (r)-[:ASSUMES_ROLE|CAN_READ*..3]->(s3:S3Bucket)
OPTIONAL MATCH (r)-[:ASSUMES_ROLE|CAN_DECRYPT*..3]->(kms:KMSKey)
OPTIONAL MATCH (r)-[:ASSUMES_ROLE|CAN_INVOKE*..3]->(lambda:AWSLambda)
OPTIONAL MATCH (r)-[:ASSUMES_ROLE|READS_TABLE*..3]->(dynamo:DynamoDBTable)
WITH r, 
     count(DISTINCT s3) as s3Count,
     count(DISTINCT kms) as kmsCount,
     count(DISTINCT lambda) as lambdaCount,
     count(DISTINCT dynamo) as dynamoCount
WITH r, 
     s3Count + (kmsCount * 2) + lambdaCount + dynamoCount as riskScore,
     s3Count, kmsCount, lambdaCount, dynamoCount
WHERE riskScore > 0
RETURN r.name as Role,
       riskScore as BlastRadiusScore,
       s3Count as S3Buckets,
       kmsCount as KMSKeys,
       lambdaCount as Lambdas,
       dynamoCount as DynamoTables
ORDER BY riskScore DESC
LIMIT 20
```

---

## Neo4j Bloom Perspectives

### For visualizing in Neo4j Bloom, save these as perspectives:

**Blast Radius Perspective:**
- Search phrase: "blast radius for {role_name}"
- Pattern: `MATCH p = (r:AWSRole {name:$role_name})-[*..4]->(target) RETURN p`

**Privilege Escalation Perspective:**
- Search phrase: "escalation paths"
- Pattern: `MATCH p = (r:AWSRole)-[:STS_ASSUME_ROLE_ALLOW*1..3]->(admin:AWSRole {is_admin:true}) RETURN p`

**Cross-Account Access Perspective:**
- Search phrase: "cross account from {account_id}"
- Pattern: `MATCH p = (r:AWSRole {account_id:$account_id})-[:STS_ASSUME_ROLE_ALLOW]->(t:AWSRole) WHERE r.account_id <> t.account_id RETURN p`

---

## Automated Blast Radius Properties

When `enable_analysis_jobs = true`, the deployment automatically calculates and stores these properties on AWSRole nodes:

### Properties Added by Blast Radius Analysis:

| Property | Type | Description |
|----------|------|-------------|
| `blast_radius_score` | Float | Overall risk score (higher = more risk) |
| `blast_radius_s3_count` | Integer | Number of S3 buckets reachable via role chains |
| `blast_radius_kms_count` | Integer | Number of KMS keys reachable |
| `blast_radius_lambda_count` | Integer | Number of Lambda functions reachable |
| `blast_radius_dynamo_count` | Integer | Number of DynamoDB tables reachable |
| `blast_radius_roles_count` | Integer | Number of roles assumable via chains |
| `high_blast_radius` | Boolean | True if score > 10 |
| `critical_blast_radius` | Boolean | True if score > 25 |
| `can_escalate_to_admin` | Boolean | True if can reach admin roles |

### 21. Roles by Pre-Calculated Blast Radius Score
```cypher
MATCH (r:AWSRole)
WHERE r.blast_radius_score IS NOT NULL
RETURN r.name, r.arn, r.blast_radius_score,
       r.blast_radius_s3_count, r.blast_radius_kms_count,
       r.blast_radius_lambda_count, r.blast_radius_roles_count,
       r.high_blast_radius, r.critical_blast_radius, r.can_escalate_to_admin
ORDER BY r.blast_radius_score DESC
LIMIT 50
```

### 22. Critical Risk Roles (Pre-Calculated)
```cypher
MATCH (r:AWSRole)
WHERE r.critical_blast_radius = true
RETURN r.name, r.arn, r.blast_radius_score
ORDER BY r.blast_radius_score DESC
```

### 23. Roles That Can Escalate to Admin (Pre-Calculated)
```cypher
MATCH (r:AWSRole)
WHERE r.can_escalate_to_admin = true
RETURN r.name, r.arn, r.blast_radius_score
ORDER BY r.blast_radius_score DESC
```

### 24. Executive Summary (Pre-Calculated)
```cypher
MATCH (r:AWSRole)
WHERE r.blast_radius_score IS NOT NULL
RETURN 
  count(r) as total_analyzed_roles,
  sum(CASE WHEN r.critical_blast_radius = true THEN 1 ELSE 0 END) as critical_roles,
  sum(CASE WHEN r.high_blast_radius = true THEN 1 ELSE 0 END) as high_risk_roles,
  sum(CASE WHEN r.can_escalate_to_admin = true THEN 1 ELSE 0 END) as admin_escalation_capable,
  round(avg(r.blast_radius_score), 2) as avg_blast_radius_score,
  max(r.blast_radius_score) as max_blast_radius_score
```

### 25. Roles by Resource Type Access
```cypher
MATCH (r:AWSRole)
WHERE r.blast_radius_score IS NOT NULL
WITH r, 
     coalesce(r.blast_radius_s3_count, 0) as s3,
     coalesce(r.blast_radius_kms_count, 0) as kms,
     coalesce(r.blast_radius_lambda_count, 0) as lambda,
     coalesce(r.blast_radius_dynamo_count, 0) as dynamo,
     coalesce(r.blast_radius_roles_count, 0) as roles
WHERE s3 > 5 OR kms > 2 OR lambda > 5 OR roles > 3
RETURN r.name, r.arn,
       s3 as s3_buckets,
       kms as kms_keys,
       lambda as lambdas,
       dynamo as dynamodb_tables,
       roles as assumable_roles,
       r.blast_radius_score as total_score
ORDER BY r.blast_radius_score DESC
```
