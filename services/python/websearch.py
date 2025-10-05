#!/usr/bin/env python3
# MCP stdio server: websearch (DuckDuckGo HTML scrape; no API key)
from mcp.server.fastmcp import FastMCP
import requests
from bs4 import BeautifulSoup
from urllib.parse import urlparse, parse_qs, unquote

app = FastMCP("websearch")

def _ddg_unwrap(href: str) -> str:
    # DuckDuckGo sometimes wraps links as /l/?kh=-1&uddg=<encoded>
    try:
        p = urlparse(href)
        if p.path.startswith("/l/"):
            qs = parse_qs(p.query)
            if "uddg" in qs:
                return unquote(qs["uddg"][0])
    except Exception:
        pass
    return href

@app.tool()
def search(query: str, max_results: int = 5, timeout: int = 15) -> list[dict]:
    """
    Perform a lightweight web search and return a list of {title, url, snippet}.
    """
    headers = {"User-Agent": "Mozilla/5.0 MCP-WebSearch/1.0"}
    # DDG HTML endpoint; POST is a bit less likely to get cached/blocked
    resp = requests.post("https://duckduckgo.com/html/", data={"q": query}, headers=headers, timeout=timeout)
    resp.raise_for_status()

    soup = BeautifulSoup(resp.text, "lxml")
    results: list[dict] = []

    for block in soup.select("div.result"):
        a = block.select_one("a.result__a") or block.select_one("a[href]")
        if not a:
            continue
        url = _ddg_unwrap(a.get("href"))
        title = a.get_text(strip=True)

        sn_el = block.select_one(".result__snippet") or block.select_one(".result__extras__url") or block.select_one("div")
        snippet = sn_el.get_text(" ", strip=True) if sn_el else ""

        results.append({"title": title, "url": url, "snippet": snippet})
        if len(results) >= max_results:
            break

    return results


if __name__ == "__main__":
    app.run()
