# Header propagation

Read this file for step 2 (find where the header gets lost) and for step 4 (fix it). [Header Propagation](https://www.okteto.com/docs/application-environments/divert/header-propagation/) explains why every service of a chain has to forward `baggage`, also the ones that nobody deploys in an Overlay Namespace.

## 1. List the flows

A flow is one hop: `source -> carrier -> destination`, such as `web -> HTTP -> orders`. For each service, list what comes in, what goes out, and what happens in between:

- **In:** HTTP and gRPC servers, message consumers, scheduled jobs, webhooks from third parties.
- **Out:** HTTP and gRPC clients, generated SDK clients, message publishers.
- **In between:** the places where a service loses the context of the request: goroutines started without the context, thread pools, background tasks, in-memory queues, and rows of an outbox table that another process publishes later.

A flow is covered only if you read both sides: the code that sends the header and the code that receives it.

## 2. Detect what already propagates

Look for a tracing library before you write any code. The signals are the dependency manifests, the startup command (`-javaagent:`, `opentelemetry-instrument`, `ddtrace-run`, `--require`), the annotations of the pods that inject an agent, and variables such as `OTEL_PROPAGATORS` or `DD_TRACE_PROPAGATION_STYLE`.

Having tracing doesn't mean that `baggage` is propagated. Check these four points in each service:

| Check | What usually fails |
|---|---|
| `baggage` is in the list of propagators | Only `tracecontext` or `b3` is configured. In Go, OpenTelemetry propagates nothing until the code sets a propagator |
| The client is instrumented | HTTP is, but the gRPC or the queue client needs its own package |
| The consumer restores the context of each message | The header is in the message, but the calls made while processing it don't carry it |
| The version supports it | Older tracers don't propagate `baggage`. Check the docs of the installed version |

A service mesh doesn't do this for the application: it can't tell which incoming request caused an outgoing one.

## 3. Fix each flow with the smallest change

Use the first option that works:

1. **Enable it in the library the service already has:** add `baggage` to its propagators, or add the package that instruments the missing client. Add to the existing configuration, never replace it: another propagator there is in use.
2. **Add the OpenTelemetry API with only the `baggage` propagator**, without tracing or exporters.
3. **Write a small module**, if the team doesn't want the dependency: it saves the header of the incoming request in its context, and adds it to the outgoing ones.

In the three cases:

- Change one place per boundary, not every call: the server middleware, the HTTP client, the gRPC interceptors, the publisher, and the consumer.
- Forward the whole value. If the service adds its own entries, append them.
- Don't send `baggage` to hosts outside the application.
- In messages, put it in the headers or attributes, or in the payload if the broker has no metadata. Set it in every publish path, including batches and retries.
- In consumers, restore it for **each message**, not once per batch, and pass it to the thread or task that does the work.

## 4. Report the flows

The plan has this table with the changes it proposes, and the final report has it with the result:

| Flow | Carrier | Status | How |
|---|---|---|---|
| `web -> orders` | HTTP | already covered | OpenTelemetry for Node.js |
| `orders -> inventory` | HTTP | fixed | middleware and client in `orders/baggage.go` |
| `nightly job -> search` | HTTP | not covered | no request starts it, so there is no header to forward |

Always list the flows that still lose the header, with the reason and who can fix them. Mark the ones you deduced and didn't verify. If every flow was already covered, say so and change nothing.
