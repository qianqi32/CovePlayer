// Node 18+，标准输出只传输 JSON-RPC。
import { createInterface } from 'node:readline';
let url;
try { url = new URL(process.env.COVE_MCP_URL); }
catch { throw new Error('请配置 COVE_MCP_URL'); }
const token = process.env.COVE_MCP_TOKEN;
if (!token || url.username || url.password || url.search || url.hash || !['http:', 'https:'].includes(url.protocol) || url.pathname !== '/mcp') {
  throw new Error('请配置 COVE_MCP_URL 和 COVE_MCP_TOKEN');
}
const headers = { Authorization: 'Bearer ' + token, Accept: 'application/json, text/event-stream', 'Content-Type': 'application/json' };
const session = 'MCP-Session-Id';
for await (const line of createInterface({ input: process.stdin, crlfDelay: Infinity })) {
  let request;
  try {
    request = JSON.parse(line);
    const response = await fetch(url, { method: 'POST', headers, body: line, redirect: 'error', signal: AbortSignal.timeout(60000) });
    if (!response.ok) throw new Error();
    if (response.headers.has(session)) headers[session] = response.headers.get(session);
    if (response.status !== 202) console.log(JSON.stringify(await response.json()));
  } catch {
    if (!request || typeof request !== 'object' || 'id' in request) console.log(JSON.stringify({ jsonrpc: '2.0', id: request?.id ?? null, error: { code: -32603, message: 'MCP request failed' } }));
  }
}
if (headers[session]) {
  try { await fetch(url, { method: 'DELETE', headers, redirect: 'error', signal: AbortSignal.timeout(3000) }); }
  catch { console.error('MCP session close failed'); }
}
