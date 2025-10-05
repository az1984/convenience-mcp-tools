import subprocess

def test_websearch():
    result = subprocess.run(
        ["curl", "-Gs", "http://localhost:8001/api/websearch", "--data-urlencode", "query=AI ethics"],
        capture_output=True,
        text=True
    )
    assert '{"action": "web_search_result"' in result.stdout

def test_webfetch():
    result = subprocess.run(
        ["curl", "-Gs", "http://localhost:8002/api/webfetch", "--data-urlencode", 'url=https://example.com'],
        capture_output=True,
        text=True
    )
    assert '{"action": "web_fetch_result"' in result.stdout
