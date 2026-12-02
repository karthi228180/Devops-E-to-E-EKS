# STEP 5: PostgreSQL database (your form data is stored here)
resource "aws_db_subnet_group" "main" {
  name       = "${var.project}-db-subnets"
  subnet_ids = aws_subnet.database[*].id # [*] means "both of them"
}

resource "aws_db_instance" "postgres" {
  identifier     = "${var.project}-postgres"
  engine         = "postgres"
  engine_version = "17"
  instance_class = "db.t4g.micro"

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name                     = "formdb"
  username                    = "appadmin"
  manage_master_user_password = true # AWS creates the password and keeps it in Secrets Manager

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible    = false

  backup_retention_period         = 7 # lower to 1 if your account plan rejects 7
  enabled_cloudwatch_logs_exports = ["postgresql"]

  skip_final_snapshot = true # lab only: destroy deletes the data permanently
}
