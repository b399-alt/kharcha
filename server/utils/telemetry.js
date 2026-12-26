const { context, metrics, SpanStatusCode, trace } = require('@opentelemetry/api');
const { logger } = require('./logger');

let sdk;
let durationHistogram;
let requestCounter;

async function startTelemetry() {
  if (!process.env.OTEL_EXPORTER_OTLP_ENDPOINT) {
    logger.warn(
      { setting: 'OTEL_EXPORTER_OTLP_ENDPOINT' },
      'OpenTelemetry export is disabled.',
    );
    return;
  }

  const { OTLPMetricExporter } = require('@opentelemetry/exporter-metrics-otlp-http');
  const { OTLPTraceExporter } = require('@opentelemetry/exporter-trace-otlp-http');
  const { MongoDBInstrumentation } = require('@opentelemetry/instrumentation-mongodb');
  const { PeriodicExportingMetricReader } = require('@opentelemetry/sdk-metrics');
  const { NodeSDK } = require('@opentelemetry/sdk-node');

  process.env.OTEL_SERVICE_NAME ??= 'kharcha-api';
  sdk = new NodeSDK({
    traceExporter: new OTLPTraceExporter(),
    metricReader: new PeriodicExportingMetricReader({
      exporter: new OTLPMetricExporter(),
      exportIntervalMillis: 15_000,
    }),
    instrumentations: [
      new MongoDBInstrumentation({
        enhancedDatabaseReporting: false,
        dbStatementSerializer: () => '[redacted]',
      }),
    ],
  });
  await sdk.start();

  const meter = metrics.getMeter('kharcha-api');
  durationHistogram = meter.createHistogram('http.server.duration', {
    description: 'HTTP request duration in milliseconds.',
    unit: 'ms',
  });
  requestCounter = meter.createCounter('http.server.requests', {
    description: 'Completed HTTP requests.',
  });
}

function requestTelemetry(req, res, next) {
  const startedAt = process.hrtime.bigint();
  const span = trace.getTracer('kharcha-api').startSpan('http.server.request', {
    attributes: { 'http.request.method': req.method },
  });

  res.once('finish', () => {
    const duration = Number(process.hrtime.bigint() - startedAt) / 1_000_000;
    const route = req.route
      ? `${req.baseUrl}${req.route.path}`
      : '/unmatched';
    const attributes = {
      'http.request.method': req.method,
      'http.route': route,
      'http.response.status_code': res.statusCode,
    };

    span.setAttributes(attributes);
    if (res.statusCode >= 500) {
      span.setStatus({ code: SpanStatusCode.ERROR });
    }
    span.end();
    durationHistogram?.record(duration, attributes);
    requestCounter?.add(1, attributes);
  });
  context.with(trace.setSpan(context.active(), span), next);
}

async function stopTelemetry() {
  if (sdk) await sdk.shutdown();
}

module.exports = { requestTelemetry, startTelemetry, stopTelemetry };
