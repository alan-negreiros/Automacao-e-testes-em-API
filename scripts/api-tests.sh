#!/usr/bin/env bash

set -euo pipefail

API_URL="${API_URL:-http://localhost:3000/api}"
MAX_RETRIES=15
RETRY_COUNT=0

echo "Waiting for API to start at ${API_URL}..."
while [ "$RETRY_COUNT" -lt "$MAX_RETRIES" ]; do
  if curl -fsS "$API_URL/health" > /dev/null; then
    echo "API is ready."
    break
  fi

  echo "API not ready yet. Waiting 2 seconds..."
  sleep 2
  RETRY_COUNT=$((RETRY_COUNT + 1))
done

if [ "$RETRY_COUNT" -eq "$MAX_RETRIES" ]; then
  echo "FAIL: API failed to start in time."
  exit 1
fi

assert_status() {
  local name="$1"
  local expected="$2"
  local actual="$3"

  if [ "$actual" != "$expected" ]; then
    echo "FAIL: ${name}. Expected HTTP ${expected}, received HTTP ${actual}."
    exit 1
  fi

  echo "PASS: ${name}."
}

assert_body_contains() {
  local name="$1"
  local body="$2"
  local expected_text="$3"

  if [[ "$body" != *"$expected_text"* ]]; then
    echo "FAIL: ${name}. Response did not contain: ${expected_text}"
    echo "Response body: ${body}"
    exit 1
  fi

  echo "PASS: ${name}."
}

request() {
  local method="$1"
  local path="$2"
  local data="${3:-}"

  if [ -n "$data" ]; then
    curl -sS -w "\n%{http_code}" -X "$method" \
      -H "Content-Type: application/json" \
      -d "$data" \
      "$API_URL$path"
  else
    curl -sS -w "\n%{http_code}" -X "$method" "$API_URL$path"
  fi
}

split_response() {
  RESPONSE_STATUS="${1##*$'\n'}"
  RESPONSE_BODY="${1%$'\n'*}"
}

echo "==================================="
echo "Running API E2E Tests"
echo "==================================="

echo "-> [Smoke 1] Healthcheck must return HTTP 200"
split_response "$(request GET "/health")"
assert_status "Smoke 1 - healthcheck status" "200" "$RESPONSE_STATUS"
assert_body_contains "Smoke 1 - healthcheck body" "$RESPONSE_BODY" "UP"

echo "-> [Smoke 2] Product listing must return HTTP 200"
split_response "$(request GET "/products")"
assert_status "Smoke 2 - products status" "200" "$RESPONSE_STATUS"
assert_body_contains "Smoke 2 - products body" "$RESPONSE_BODY" "Nexus Quantum Watch"

TEST_EMAIL="ci-user@example.com"
TEST_PASSWORD="password123"

echo "-> [Sanity 1] User registration must succeed with valid data"
split_response "$(request POST "/register" "{\"name\":\"CI User\",\"email\":\"${TEST_EMAIL}\",\"password\":\"${TEST_PASSWORD}\"}")"
assert_status "Sanity 1 - register valid user" "200" "$RESPONSE_STATUS"
assert_body_contains "Sanity 1 - register body" "$RESPONSE_BODY" "success"

echo "-> [Sanity 2] Duplicate e-mail registration must be blocked"
split_response "$(request POST "/register" "{\"name\":\"CI User\",\"email\":\"${TEST_EMAIL}\",\"password\":\"${TEST_PASSWORD}\"}")"
assert_status "Sanity 2 - duplicate email" "400" "$RESPONSE_STATUS"
assert_body_contains "Sanity 2 - duplicate email body" "$RESPONSE_BODY" "cadastrado"

echo "-> [Regression 1] Login must work after registration"
split_response "$(request POST "/login" "{\"email\":\"${TEST_EMAIL}\",\"password\":\"${TEST_PASSWORD}\"}")"
assert_status "Regression 1 - login valid user" "200" "$RESPONSE_STATUS"
assert_body_contains "Regression 1 - login body" "$RESPONSE_BODY" "Login realizado"

echo "-> [Regression 2] Checkout must process a cart successfully"
split_response "$(request POST "/checkout" '{"cart":[{"id":1,"name":"Nexus Quantum Watch","price":1299,"quantity":1}],"method":"pix"}')"
assert_status "Regression 2 - checkout success" "200" "$RESPONSE_STATUS"
assert_body_contains "Regression 2 - checkout body" "$RESPONSE_BODY" "Pedido processado"

echo "==================================="
echo "All API E2E tests passed successfully."
echo "==================================="
