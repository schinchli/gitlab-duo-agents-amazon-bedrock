#!/bin/bash
# Points GitLab at the self-hosted AI Gateway and adds both Bedrock models.
# Run as root on the GitLab machine, after the licence is active and the beta terms are accepted.
# Usage: connect-models.sh <gitlab-url> <gateway-host>     Token with "api" scope in /root/.gl-token
# Ergo's proxy key: copy LITELLM_MASTER_KEY from /srv/aigw/litellm.env on the gateway to /root/.litellm-key
set -euo pipefail
GITLAB=$1 GATEWAY=$2

gq() { # gq <query> <variables json>
  local out
  out=$(jq -n --arg q "$1" --argjson v "$2" '{query:$q,variables:$v}' |
    curl -fsS -H "PRIVATE-TOKEN: $(cat /root/.gl-token)" -H 'Content-Type: application/json' -d @- "$GITLAB/api/graphql")
  jq -e '(.errors // []) == [] and ([.data[]?.errors[]?] == [])' <<<"$out" >/dev/null || { echo "GitLab refused: $out" >&2; return 1; }
  echo "$out"
}

# Bedrock agent runs can outlast the 120 second default.
gq 'mutation($i: DuoSettingsUpdateInput!){duoSettingsUpdate(input:$i){errors}}' \
  "$(jq -n --arg g "$GATEWAY" '{i:{aiGatewayUrl:"https://\($g)",duoAgentPlatformServiceUrl:"\($g):8443",selfHostedDuoAgentPlatformServiceSecure:true,aiGatewayTimeoutSeconds:300}}')" >/dev/null

add() { # add <input json>: test the connection, then save the model and print its id
  gq 'mutation($i: AiSelfHostedModelConnectionCheckInput!){aiSelfHostedModelConnectionCheck(input:$i){result{success message} errors}}' "{\"i\":$1}" |
    jq -e '.data.aiSelfHostedModelConnectionCheck.result | .success or error(.message)' >/dev/null
  gq 'mutation($i: AiSelfHostedModelCreateInput!){aiSelfHostedModelCreate(input:$i){selfHostedModel{id} errors}}' "{\"i\":$1}" |
    jq -r .data.aiSelfHostedModelCreate.selfHostedModel.id
}
sleep 60 # GitLab caches the gateway address; a check straight after saving can say it is not configured

claude=$(add '{"name":"Claude Sonnet 4.6","model":"CLAUDE_3","provider":"BEDROCK","identifier":"bedrock/us.anthropic.claude-sonnet-4-6"}')
ergo=$(add "$(jq -nc --rawfile k /root/.litellm-key '{name:"Amazon Ergo 1.0 (via proxy)",model:"GENERAL",provider:"API",endpoint:"http://litellm:4000/v1",identifier:"custom_openai/ergo",apiToken:($k|rtrimstr("\n"))}')")

# Until a feature is assigned, it does not use this gateway. Start with Claude everywhere.
features=$(gq '{aiFeatureSettings{nodes{feature}}}' '{}' | jq -c '[.data.aiFeatureSettings.nodes[].feature|ascii_upcase]')
gq 'mutation($i: AiFeatureSettingUpdateInput!){aiFeatureSettingUpdate(input:$i){errors}}' \
  "$(jq -n --argjson f "$features" --arg m "$claude" '{i:{features:$f,provider:"SELF_HOSTED",aiSelfHostedModelId:$m}}')" >/dev/null
echo "Claude: $claude  Ergo: $ergo"
