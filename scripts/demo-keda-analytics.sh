#!/bin/bash
#  Envia mensagens SQS e mostra KEDA escalando analytics-service

QUEUE_URL="https://sqs.us-east-1.amazonaws.com/964177143569/feature-flag-dev-evaluation-events"
REGION="us-east-1"
COUNT=${1:-100}
BATCHES=$(( (COUNT + 9) / 10 ))

echo "╔══════════════════════════════════════════════════════════╗"
echo "║   📬 DEMO: KEDA escalando analytics-service (SQS)      ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo ""

echo "📊 Estado ANTES:"
echo "---"
kubectl get scaledobject -n feature-flag-dev
echo "---"
kubectl get pods -n feature-flag-dev -l app=analytics-service
echo ""

echo "📬 Enviando $COUNT mensagens para SQS (batch de 10)..."
FLAGS=("feature-dark-mode" "feature-new-checkout" "feature-beta-dashboard" "feature-ai-search" "feature-notifications")
SENT=0

for b in $(seq 1 $BATCHES); do
  ENTRIES=""
  for i in $(seq 1 10); do
    TOTAL=$((( (b-1) * 10 ) + i))
    [ $TOTAL -gt $COUNT ] && break
    FLAG=${FLAGS[$((RANDOM % ${#FLAGS[@]}))]}
    RESULT=$([ $((RANDOM % 2)) -eq 0 ] && echo true || echo false)
    TS=$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)
    BODY="{\\\"event_type\\\":\\\"flag_evaluation\\\",\\\"flag_name\\\":\\\"$FLAG\\\",\\\"user_id\\\":\\\"user-$((RANDOM % 1000))\\\",\\\"result\\\":$RESULT,\\\"timestamp\\\":\\\"$TS\\\"}"
    [ -n "$ENTRIES" ] && ENTRIES="$ENTRIES,"
    ENTRIES="$ENTRIES{\"Id\":\"msg-$b-$i\",\"MessageBody\":\"$BODY\"}"
    SENT=$TOTAL
  done
  aws sqs send-message-batch --queue-url "$QUEUE_URL" --entries "[$ENTRIES]" --region "$REGION" > /dev/null 2>&1
  echo -ne "  Enviadas: $SENT/$COUNT\r"
done
echo "  ✅ $SENT mensagens enviadas!              "
echo ""

echo "⏳ Monitorando KEDA a cada 10s..."
echo ""

for i in $(seq 1 10); do
    sleep 10
    QUEUE_MSGS=$(aws sqs get-queue-attributes --queue-url "$QUEUE_URL" --attribute-names ApproximateNumberOfMessages --region "$REGION" --query "Attributes.ApproximateNumberOfMessages" --output text 2>/dev/null)
    PODS=$(kubectl get pods -n feature-flag-dev -l app=analytics-service --no-headers 2>/dev/null | grep -c Running)
    REPLICAS=$(kubectl get deployment analytics-service -n feature-flag-dev -o jsonpath="{.spec.replicas}" 2>/dev/null)
    echo "━━━ [$(date +%H:%M:%S)] Checkpoint $i/10 ━━━"
    echo "  📬 Mensagens na fila: $QUEUE_MSGS"
    echo "  📦 Pods Running: $PODS | Replicas desejadas: $REPLICAS"
    kubectl get pods -n feature-flag-dev -l app=analytics-service --no-headers 2>/dev/null
    echo ""
done

echo "╔══════════════════════════════════════════════════════════╗"
echo "║   📊 VERIFICANDO DYNAMODB                              ║"
echo "╚══════════════════════════════════════════════════════════╝"
DYNAMO_COUNT=$(aws dynamodb scan --table-name feature-flag-dev-analytics-events --region "$REGION" --select COUNT --query "Count" --output text 2>/dev/null)
echo "  Total de registros no DynamoDB: $DYNAMO_COUNT"
echo ""

echo "📊 Estado DEPOIS:"
echo "---"
kubectl get scaledobject -n feature-flag-dev
echo "---"
kubectl get pods -n feature-flag-dev -l app=analytics-service
echo ""
echo "✅ Demo concluída!"
