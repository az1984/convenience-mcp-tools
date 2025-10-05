# WebSearch Test
curl -X POST "http://localhost:8001/api/websearch" \
-H "Content-Type: application/json" \
-d '{"query": "AI ethics frameworks"}'

# WebFetch Test
curl -X POST "http://localhost:8002/api/webfetch" \
-H "Content-Type: application/json" \
-d '{"url": "https://example.com", "max_links": 5}'
