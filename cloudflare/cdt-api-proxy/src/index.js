const UPSTREAM = "https://api-cdt.junpgle.me";

addEventListener("fetch", (event) => {
  event.respondWith(handleRequest(event.request));
});

async function handleRequest(request) {
  const incoming = new URL(request.url);
  const path = incoming.pathname;

  const allowed =
    path.startsWith("/api/") ||
    path === "/api" ||
    path === "/mcp" ||
    path.startsWith("/mcp/") ||
    path === "/ws" ||
    path.startsWith("/ws/") ||
    path === "/turnstile" ||
    path.startsWith("/turnstile/");

  if (!allowed) {
    return new Response("Not found", { status: 404 });
  }

  const upstream = new URL(UPSTREAM);
  upstream.pathname =
    path === "/ws" || path.startsWith("/ws/")
      ? path.slice(3) || "/"
      : path;
  upstream.search = incoming.search;

  const headers = new Headers(request.headers);
  headers.delete("host");

  const init = {
    method: request.method,
    headers,
    redirect: "manual",
  };

  if (request.method !== "GET" && request.method !== "HEAD") {
    init.body = request.body;
  }

  try {
    return await fetch(new Request(upstream.toString(), init));
  } catch (_) {
    return new Response(
      JSON.stringify({
        success: false,
        error: "API proxy upstream unavailable",
      }),
      {
        status: 502,
        headers: {
          "Content-Type": "application/json; charset=utf-8",
          "Cache-Control": "no-store",
        },
      },
    );
  }
}
