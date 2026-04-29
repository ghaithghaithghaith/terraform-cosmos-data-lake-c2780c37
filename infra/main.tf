
# ─────────────────────────────────────────────────────────────────────────────
# Remote backend — state stored in S3, locking via DynamoDB
# (Provisioned by the bootstrap/ folder)
# ─────────────────────────────────────────────────────────────────────────────
terraform {
  backend "s3" {
    bucket         = "tfstate-cosmos-data-lake-23gz1eoj"
    key            = "infra/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "tflock-cosmos-data-lake-23gz1eoj"
    encrypt        = true
  }
}

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_availability_zones" "available" {
  state = "available"
}

resource "random_string" "suffix" {
  length  = 18
  special = false
  upper   = false
}

locals {
  name_suffix = random_string.suffix.result

  vpc_name              = "physics-platform-vpc-${local.name_suffix}"
  public_subnet_name    = "physics-platform-public-subnet-${local.name_suffix}"
  private_subnet_name_1 = "physics-platform-private-subnet-a-${local.name_suffix}"
  private_subnet_name_2 = "physics-platform-private-subnet-b-${local.name_suffix}"
  igw_name              = "physics-platform-igw-${local.name_suffix}"
  route_table_name      = "physics-platform-public-rt-${local.name_suffix}"
  sg_name               = "physics-platform-sg-${local.name_suffix}"
  db_subnet_group_name  = "physics-platform-dbsubnet-${local.name_suffix}"
  rds_identifier        = "physics-platform-postgres-${local.name_suffix}"

  raw_bucket_name     = "physics-raw-${local.name_suffix}"
  curated_bucket_name = "physics-curated-${local.name_suffix}"
  temp_bucket_name    = "physics-temp-${local.name_suffix}"
  scripts_bucket_name = "physics-scripts-${local.name_suffix}"

  lambda_name           = "physics-ingest-lambda-${local.name_suffix}"
  glue_db_name          = "physics_glue_catalog_${local.name_suffix}"
  athena_db_name        = "physics_athena_${local.name_suffix}"
  athena_workgroup_name = "physics-athena-wg-${local.name_suffix}"

  lambda_test_key    = "lambda/test_ingest.zip"
  glue_test_key      = "glue/test_transform.py"
  lambda_test_source = "${path.module}/lambda_test/lambda_function.py"
  lambda_test_zip    = "${path.module}/lambda_test/lambda_function.zip"
  glue_test_source   = "${path.module}/glue_test/transform.py"
}

resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = local.vpc_name
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = local.igw_name
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.0.0/24"
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = {
    Name = local.public_subnet_name
  }
}

resource "aws_subnet" "private_a" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.1.0/24"
  availability_zone = data.aws_availability_zones.available.names[0]

  tags = {
    Name = local.private_subnet_name_1
  }
}

resource "aws_subnet" "private_b" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.2.0/24"
  availability_zone = data.aws_availability_zones.available.names[1]

  tags = {
    Name = local.private_subnet_name_2
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = local.route_table_name
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_security_group" "main" {
  name        = local.sg_name
  description = "Minimal connectivity for physics data platform"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "PostgreSQL from Lambda and Glue within VPC"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    self        = true
  }

  egress {
    description = "Allow outbound HTTPS for AWS APIs and external API ingestion"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow PostgreSQL to RDS within VPC"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.main.cidr_block]
  }

  tags = {
    Name = local.sg_name
  }
}

resource "aws_db_subnet_group" "main" {
  name       = local.db_subnet_group_name
  subnet_ids = [aws_subnet.private_a.id, aws_subnet.private_b.id]

  tags = {
    Name = local.db_subnet_group_name
  }
}

resource "aws_iam_role" "lambda" {
  name = "physics-lambda-role-${local.name_suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRole"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role" "glue" {
  name = "physics-glue-role-${local.name_suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRole"
      Principal = {
        Service = "glue.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role" "athena" {
  name = "physics-athena-role-${local.name_suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRole"
      Principal = {
        Service = "athena.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role" "s3_access" {
  name = "physics-s3-access-role-${local.name_suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRole"
      Principal = {
        Service = [
          "lambda.amazonaws.com",
          "glue.amazonaws.com",
          "athena.amazonaws.com"
        ]
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "lambda_vpc" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_iam_role_policy_attachment" "glue_service" {
  role       = aws_iam_role.glue.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

resource "aws_iam_policy" "s3_access" {
  name = "physics-s3-access-policy-${local.name_suffix}"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ListBuckets"
        Effect = "Allow"
        Action = [
          "s3:ListAllMyBuckets",
          "s3:GetBucketLocation"
        ]
        Resource = "*"
      },
      {
        Sid    = "RawCuratedTempScriptsAccess"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.raw.arn,
          "${aws_s3_bucket.raw.arn}/*",
          aws_s3_bucket.curated.arn,
          "${aws_s3_bucket.curated.arn}/*",
          aws_s3_bucket.temp.arn,
          "${aws_s3_bucket.temp.arn}/*",
          aws_s3_bucket.scripts.arn,
          "${aws_s3_bucket.scripts.arn}/*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "s3_access" {
  role       = aws_iam_role.s3_access.name
  policy_arn = aws_iam_policy.s3_access.arn
}

resource "aws_iam_policy" "lambda_s3" {
  name = "physics-lambda-s3-policy-${local.name_suffix}"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.raw.arn,
          "${aws_s3_bucket.raw.arn}/*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_s3" {
  role       = aws_iam_role.lambda.name
  policy_arn = aws_iam_policy.lambda_s3.arn
}

resource "aws_iam_policy" "glue_s3" {
  name = "physics-glue-s3-policy-${local.name_suffix}"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.raw.arn,
          "${aws_s3_bucket.raw.arn}/*",
          aws_s3_bucket.curated.arn,
          "${aws_s3_bucket.curated.arn}/*",
          aws_s3_bucket.temp.arn,
          "${aws_s3_bucket.temp.arn}/*",
          aws_s3_bucket.scripts.arn,
          "${aws_s3_bucket.scripts.arn}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "glue:*"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "glue_s3" {
  role       = aws_iam_role.glue.name
  policy_arn = aws_iam_policy.glue_s3.arn
}

resource "aws_iam_policy" "athena_access" {
  name = "physics-athena-policy-${local.name_suffix}"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "athena:*"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:GetDatabases",
          "glue:GetTable",
          "glue:GetTables",
          "glue:GetPartition",
          "glue:GetPartitions"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.curated.arn,
          "${aws_s3_bucket.curated.arn}/*",
          aws_s3_bucket.temp.arn,
          "${aws_s3_bucket.temp.arn}/*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "athena_access" {
  role       = aws_iam_role.athena.name
  policy_arn = aws_iam_policy.athena_access.arn
}

resource "aws_s3_bucket" "raw" {
  bucket = local.raw_bucket_name
}

resource "aws_s3_bucket" "curated" {
  bucket = local.curated_bucket_name
}

resource "aws_s3_bucket" "temp" {
  bucket = local.temp_bucket_name
}

resource "aws_s3_bucket" "scripts" {
  bucket = local.scripts_bucket_name
}

resource "local_file" "lambda_test_source" {
  filename = local.lambda_test_source
  content  = <<EOF
def lambda_handler(event, context):
    return {
        "statusCode": 200,
        "body": "Hello World"
    }
EOF
}

data "archive_file" "lambda_test_zip" {
  type        = "zip"
  source_file = local_file.lambda_test_source.filename
  output_path = local.lambda_test_zip
}

resource "aws_s3_object" "lambda_test_zip" {
  bucket = aws_s3_bucket.scripts.id
  key    = local.lambda_test_key
  source = data.archive_file.lambda_test_zip.output_path
  etag   = data.archive_file.lambda_test_zip.output_base64sha256
}

resource "local_file" "glue_test_source" {
  filename = local.glue_test_source
  content  = <<EOF
print("Hello from TEST script")
EOF
}

resource "aws_s3_object" "glue_test_script" {
  bucket  = aws_s3_bucket.scripts.id
  key     = local.glue_test_key
  content = local_file.glue_test_source.content
}

resource "aws_s3_bucket_versioning" "raw" {
  bucket = aws_s3_bucket.raw.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_versioning" "curated" {
  bucket = aws_s3_bucket.curated.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_versioning" "temp" {
  bucket = aws_s3_bucket.temp.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_versioning" "scripts" {
  bucket = aws_s3_bucket.scripts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_db_instance" "postgres" {
  identifier              = local.rds_identifier
  allocated_storage       = 20
  engine                  = "postgres"
  engine_version          = "16.3"
  instance_class          = var.rds_instance_class
  db_name                 = var.rds_db_name
  username                = var.rds_master_username
  password                = var.rds_master_password
  port                    = 5432
  db_subnet_group_name    = aws_db_subnet_group.main.name
  vpc_security_group_ids  = [aws_security_group.main.id]
  publicly_accessible     = false
  multi_az                = false
  storage_encrypted       = true
  skip_final_snapshot     = true
  apply_immediately       = true
  backup_retention_period = 0
  deletion_protection     = false
}

resource "aws_lambda_function" "ingest" {
  function_name = local.lambda_name
  role          = aws_iam_role.lambda.arn
  handler       = "lambda_function.lambda_handler"
  runtime       = "python3.12"
  timeout       = 60
  memory_size   = 256
  s3_bucket     = aws_s3_bucket.scripts.id
  s3_key        = aws_s3_object.lambda_test_zip.key

  vpc_config {
    subnet_ids         = [aws_subnet.private_a.id, aws_subnet.private_b.id]
    security_group_ids = [aws_security_group.main.id]
  }

  environment {
    variables = {
      RAW_BUCKET = aws_s3_bucket.raw.bucket
    }
  }

  depends_on = [
    aws_s3_object.lambda_test_zip,
    aws_iam_role_policy_attachment.lambda_basic,
    aws_iam_role_policy_attachment.lambda_vpc,
    aws_iam_role_policy_attachment.lambda_s3
  ]
}

resource "aws_glue_catalog_database" "physics" {
  name = local.glue_db_name
}

resource "aws_glue_catalog_table" "raw_physics" {
  name          = "raw_physics_${local.name_suffix}"
  database_name = aws_glue_catalog_database.physics.name
  table_type    = "EXTERNAL_TABLE"

  parameters = {
    classification = "json"
  }

  storage_descriptor {
    location      = "s3://${aws_s3_bucket.raw.bucket}/"
    input_format  = "org.apache.hadoop.mapred.TextInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"

    ser_de_info {
      name                  = "raw_physics_ser_de"
      serialization_library = "org.openx.data.jsonserde.JsonSerDe"
    }

    columns {
      name = "payload"
      type = "string"
    }
  }
}

resource "aws_glue_catalog_table" "curated_physics" {
  name          = "curated_physics_${local.name_suffix}"
  database_name = aws_glue_catalog_database.physics.name
  table_type    = "EXTERNAL_TABLE"

  parameters = {
    classification = "parquet"
  }

  storage_descriptor {
    location      = "s3://${aws_s3_bucket.curated.bucket}/"
    input_format  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"

    ser_de_info {
      name                  = "curated_physics_ser_de"
      serialization_library = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    }

    columns {
      name = "result_id"
      type = "string"
    }

    columns {
      name = "measurement"
      type = "double"
    }
  }
}

resource "aws_glue_job" "transform" {
  name              = "physics-transform-job-${local.name_suffix}"
  role_arn          = aws_iam_role.glue.arn
  glue_version      = "5.0"
  number_of_workers = 2
  worker_type       = "G.1X"
  timeout           = 60
  max_retries       = 0

  command {
    name            = "glueetl"
    script_location = "s3://${aws_s3_bucket.scripts.bucket}/${aws_s3_object.glue_test_script.key}"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--TempDir"                          = "s3://${aws_s3_bucket.temp.bucket}/glue-temp/"
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-metrics"                   = ""
    "--raw_bucket"                       = aws_s3_bucket.raw.bucket
    "--curated_bucket"                   = aws_s3_bucket.curated.bucket
    "--glue_database"                    = aws_glue_catalog_database.physics.name
  }

  depends_on = [
    aws_s3_object.glue_test_script,
    aws_iam_role_policy_attachment.glue_service,
    aws_iam_role_policy_attachment.glue_s3
  ]
}

resource "aws_athena_database" "physics" {
  name   = local.athena_db_name
  bucket = aws_s3_bucket.temp.id
}

resource "aws_athena_workgroup" "physics" {
  name = local.athena_workgroup_name

  configuration {
    result_configuration {
      output_location = "s3://${aws_s3_bucket.temp.bucket}/athena-results/"
    }
  }
}

resource "aws_athena_named_query" "curated_summary" {
  name      = "curated_summary_${local.name_suffix}"
  database  = aws_athena_database.physics.name
  workgroup = aws_athena_workgroup.physics.id
  query     = "SELECT result_id, measurement FROM ${aws_glue_catalog_database.physics.name}.${aws_glue_catalog_table.curated_physics.name} LIMIT 10;"
}

resource "aws_athena_named_query" "raw_count" {
  name      = "raw_count_${local.name_suffix}"
  database  = aws_athena_database.physics.name
  workgroup = aws_athena_workgroup.physics.id
  query     = "SELECT count(*) AS raw_records FROM ${aws_glue_catalog_database.physics.name}.${aws_glue_catalog_table.raw_physics.name};"
}
