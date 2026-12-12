"""Records a CloudWatch alarm received through SNS in DynamoDB and S3."""
import json
import os
import uuid
from datetime import datetime, timezone

import boto3

table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])
s3 = boto3.client("s3")
BUCKET = os.environ["BUCKET_NAME"]


def handler(event, context):
    ids = []
    for record in event.get("Records", []):
        message = record["Sns"]["Message"]
        try:
            alarm = json.loads(message)
        except json.JSONDecodeError:
            alarm = {"raw": message}

        now = datetime.now(timezone.utc)
        incident = {
            "id": str(uuid.uuid4()),
            "timestamp": now.isoformat(),
            "alarm": alarm.get("AlarmName", "unknown"),
            "state": alarm.get("NewStateValue", "unknown"),
            "reason": alarm.get("NewStateReason", message),
        }
        table.put_item(Item=incident)
        s3.put_object(
            Bucket=BUCKET,
            Key=f"incidents/{now:%Y/%m/%d}/{incident['id']}.json",
            Body=json.dumps({"incident": incident, "alarm": alarm}, indent=2),
            ContentType="application/json",
        )
        print(f"Recorded incident {incident['id']}")
        ids.append(incident["id"])
    return {"incidents": ids}
