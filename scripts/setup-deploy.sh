#!/usr/bin/env bash
# One-time setup, run by the project owner in Google Cloud Shell.
# Lets GitHub Actions on the main branch of this repository, and nothing else,
# deploy to Firebase Hosting. Creates no key or password. Safe to run again.
set -euo pipefail

PROJECT=chess-puzzles2
REPO_ID=808328683 # github.com/joelcato/chess_puzzles2
SA=github-deploy@$PROJECT.iam.gserviceaccount.com
POOL=(--project="$PROJECT" --location=global)

NUMBER=$(gcloud projects describe "$PROJECT" --format='value(projectNumber)')

gcloud services enable iam.googleapis.com iamcredentials.googleapis.com \
  sts.googleapis.com firebasehosting.googleapis.com --project="$PROJECT"

gcloud iam service-accounts describe "$SA" --project="$PROJECT" >/dev/null 2>&1 ||
  gcloud iam service-accounts create github-deploy --project="$PROJECT" \
    --display-name="GitHub Actions deploy"

gcloud iam workload-identity-pools describe github "${POOL[@]}" >/dev/null 2>&1 ||
  gcloud iam workload-identity-pools create github "${POOL[@]}" --display-name="GitHub Actions"

gcloud iam workload-identity-pools providers describe chess-puzzles2 \
  "${POOL[@]}" --workload-identity-pool=github >/dev/null 2>&1 ||
  gcloud iam workload-identity-pools providers create-oidc chess-puzzles2 \
    "${POOL[@]}" --workload-identity-pool=github \
    --issuer-uri=https://token.actions.githubusercontent.com \
    --attribute-mapping="google.subject=assertion.sub,attribute.repository_id=assertion.repository_id" \
    --attribute-condition="assertion.repository_id=='$REPO_ID' && assertion.ref=='refs/heads/main'"

# A new service account can take a few seconds to become visible.
retry() { for _ in 1 2 3 4 5; do "$@" >/dev/null && return; sleep 5; done; return 1; }

for role in roles/firebasehosting.admin roles/serviceusage.apiKeysViewer; do
  retry gcloud projects add-iam-policy-binding "$PROJECT" \
    --member="serviceAccount:$SA" --role="$role" --condition=None
done

retry gcloud iam service-accounts add-iam-policy-binding "$SA" --project="$PROJECT" \
  --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/$NUMBER/locations/global/workloadIdentityPools/github/attribute.repository_id/$REPO_ID"

echo "Done. GitHub Actions can now deploy $PROJECT."
