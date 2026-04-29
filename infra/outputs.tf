output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnet_id" {
  value = aws_subnet.public.id
}

output "private_subnet_a_id" {
  value = aws_subnet.private_a.id
}

output "private_subnet_b_id" {
  value = aws_subnet.private_b.id
}

output "security_group_id" {
  value = aws_security_group.main.id
}

output "db_subnet_group_name" {
  value = aws_db_subnet_group.main.name
}

output "rds_instance_arn" {
  value = aws_db_instance.postgres.arn
}

output "rds_instance_address" {
  value = aws_db_instance.postgres.address
}

output "rds_instance_endpoint" {
  value = aws_db_instance.postgres.endpoint
}

output "rds_instance_port" {
  value = aws_db_instance.postgres.port
}

output "rds_instance_id" {
  value = aws_db_instance.postgres.id
}

output "lambda_function_arn" {
  value = aws_lambda_function.ingest.arn
}

output "lambda_function_invoke_arn" {
  value = aws_lambda_function.ingest.invoke_arn
}

output "lambda_function_name" {
  value = aws_lambda_function.ingest.function_name
}

output "glue_job_arn" {
  value = aws_glue_job.transform.arn
}

output "glue_job_id" {
  value = aws_glue_job.transform.id
}

output "athena_named_query_curated_summary_id" {
  value = aws_athena_named_query.curated_summary.id
}

output "athena_named_query_raw_count_id" {
  value = aws_athena_named_query.raw_count.id
}

output "raw_bucket_name" {
  value = aws_s3_bucket.raw.id
}

output "curated_bucket_name" {
  value = aws_s3_bucket.curated.id
}

output "temp_bucket_name" {
  value = aws_s3_bucket.temp.id
}

output "scripts_bucket_name" {
  value = aws_s3_bucket.scripts.id
}

output "glue_catalog_database_name" {
  value = aws_glue_catalog_database.physics.name
}

output "athena_database_name" {
  value = aws_athena_database.physics.id
}

output "athena_workgroup_name" {
  value = aws_athena_workgroup.physics.id
}

output "lambda_role_arn" {
  value = aws_iam_role.lambda.arn
}

output "glue_role_arn" {
  value = aws_iam_role.glue.arn
}

output "athena_role_arn" {
  value = aws_iam_role.athena.arn
}

output "s3_access_role_arn" {
  value = aws_iam_role.s3_access.arn
}

output "lambda_test_zip_s3_uri" {
  value = "s3://${aws_s3_bucket.scripts.bucket}/${aws_s3_object.lambda_test_zip.key}"
}

output "glue_test_script_s3_uri" {
  value = "s3://${aws_s3_bucket.scripts.bucket}/${aws_s3_object.glue_test_script.key}"
}
