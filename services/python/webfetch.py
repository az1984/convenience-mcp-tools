#!/usr/bin/env python3
# MCP stdio server: webfetch
from mcp.server.fastmcp import FastMCP
import requests
from bs4 import BeautifulSoup

app = FastMCP("webfetch")

@app.tool()
def fetch(url: str, max_bytes: int = 131072, timeout: int = 15) -> str:
    """
    Fetch a URL and return readable text.
    - Strips <script>/<style>/<noscript>
    - Truncates to max_bytes (UTF-8)
    """
    headers = {"User-Agent": "Mozilla/5.0 MCP-WebFetch/1.0"}
    r = requests.get(url, headers=headers, timeout=timeout)
    r.raise_for_status()

    content_type = (r.headers.get("content-type") or "").lower()
    if "text/html" in content_type:
        soup = BeautifulSoup(r.text, "lxml")
        for tag in soup(["script", "style", "noscript"]):
            tag.decompose()
        text = soup.get_text("\n", strip=True)
    else:
        # Best-effort decode for non-HTML text-ish content
        text = r.text

    data = text.encode("utf-8", errors="ignore")
    if len(data) > max_bytes:
        data = data[:max_bytes]
    return data.decode("utf-8", errors="ignore")


if __name__ == "__main__":
    app.run()
