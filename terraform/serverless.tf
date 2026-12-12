# Node CPU alarm -> SNS -> Lambda -> DynamoDB + S3

resource "aws_sns_topic" "alerts" {
  name = "shopops-alerts"
}

# The Learner Lab denies s3:GetBucketObjectLockConfiguration, which the aws_s3_bucket
# resource always calls, so the bucket is created through CloudFormation.
locals {
  incidents_bucket = "shopops-incidents-${data.aws_caller_identity.current.account_id}"
}

resource "aws_cloudformation_stack" "incidents_bucket" {
  name = "shopops-incidents-bucket"

  template_body = jsonencode({
    Resources = {
      Bucket = {
        Type = "AWS::S3::Bucket"
        Properties = {
          BucketName = local.incidents_bucket
          PublicAccessBlockConfiguration = {
            BlockPublicAcls       = true
            BlockPublicPolicy     = true
            IgnorePublicAcls      = true
            RestrictPublicBuckets = true
          }
        }
      }
    }
  })
}

data "archive_file" "remediation" {
  type        = "zip"
  source_file = "${path.module}/../lambda/handler.py"
  output_path = "${path.module}/build/remediation.zip"
}

resource "aws_lambda_function" "remediation" {
  function_name    = "shopops-remediation"
  role             = data.aws_iam_role.lab_role.arn
  runtime          = "python3.12"
  handler          = "handler.handler"
  filename         = data.archive_file.remediation.output_path
  source_code_hash = data.archive_file.remediation.output_base64sha256
  timeout          = 30
  depends_on       = [aws_cloudformation_stack.incidents_bucket]

  environment {
    variables = {
      TABLE_NAME  = aws_dynamodb_table.incidents.name
      BUCKET_NAME = local.incidents_bucket
    }
  }
}

resource "aws_lambda_permission" "sns" {
  statement_id  = "AllowSNS"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.remediation.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.alerts.arn
}

resource "aws_sns_topic_subscription" "lambda" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.remediation.arn
}

resource "aws_cloudwatch_metric_alarm" "node_cpu" {
  alarm_name          = "shopops-node-cpu-high"
  alarm_description   = "Average CPU of the EKS worker nodes above 75%"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 1
  threshold           = 75
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_sns_topic.alerts.arn]

  dimensions = {
    AutoScalingGroupName = aws_eks_node_group.workers.resources[0].autoscaling_groups[0].name
  }
}
