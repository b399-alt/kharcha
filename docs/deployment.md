# Production deployment

## Deploy with Docker

1. Copy `server/.env.example` outside the repository and fill every required
   value.
2. Run:

   ```sh
   docker compose up -d --build
   curl -f http://127.0.0.1:4000/health
   ```

3. Put a TLS terminating reverse proxy in front of the API. Set
   `TRUST_PROXY_HOPS` to the exact number of trusted proxy hops.
4. Use a managed MongoDB deployment with TLS, restricted network access,
   least-privilege credentials, and automated backups.
5. Use the Redis service for multi-replica deployments and set
   `REDIS_PASSWORD` for the Compose stack.
6. Configure email (`BREVO_API_KEY` and `EMAIL_FROM`, or `EMAIL_WEBHOOK_URL`), `KHARCHA_PUBLIC_API_URL`,
   `EMAIL_WEBHOOK_TOKEN`, and the provider-compatible public verification/reset
   URLs.

The Compose stack is suitable for a single server. It is not a substitute for
managed database, Redis, monitoring, or backup facilities.

## Deploy with the Render blueprint

`render.yaml` is prepared for a Docker web service. Supply the Blueprint
environment secrets in Render:

- `MONGODB_URI`
- `JWT_SECRET`
- `KHARCHA_PUBLIC_API_URL`
- `BREVO_API_KEY` and `EMAIL_FROM`, or `EMAIL_WEBHOOK_URL`
- `EMAIL_WEBHOOK_TOKEN`
- `REDIS_URL`
- `CORS_ORIGINS`
- `OTEL_EXPORTER_OTLP_ENDPOINT`

Then verify `https://<public-host>/health` returns HTTP 200 and that MongoDB
and Redis report connected. No credentials are stored in this repository.
