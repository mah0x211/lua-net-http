lua-net-http
====

[![test](https://github.com/mah0x211/lua-net-http/actions/workflows/test.yml/badge.svg)](https://github.com/mah0x211/lua-net-http/actions/workflows/test.yml)
[![codecov](https://codecov.io/gh/mah0x211/lua-net-http/branch/master/graph/badge.svg)](https://codecov.io/gh/mah0x211/lua-net-http)

http module for lua.

**NOTE: this module is under heavy development.**


***


## Installation

```
luarocks install net-http
```


## Usage


### Server

```lua
local format = string.format
local server = require('net.http.server')
local responder = require('net.http.responder')

-- create server with SO_REUSEADDR option
local s = server.new('127.0.0.1:8080', {
    reuseaddr = true,
})
s:listen()

local conn = s:accept()
local req = conn:read_request()
-- dump request
print('REQUEST ===')
print(format('%s %s HTTP/%.1f', req.method, req.uri, req.version))
for _, k, v in req.header:pairs() do
    print(format('%s: %s', k, v))
end
print('')
local content = req.content:read()
print(content)
print('')

-- reply response
local res = responder.new(conn)
res.header:set('content-type', 'text/plain')
res:ok('reply ' .. (content or '') .. '\n')
res:flush()
conn:close()

-- $ lua ./server.lua
-- REQUEST ===
-- GET / HTTP/1.1
-- User-Agent: lua-net-http
-- Content-Length: 11
-- Content-Type: application/octet-stream
-- Host: 127.0.0.1:8080
--
-- foo/bar/baz
```

### Client

```lua
local format = string.format
local fetch = require('net.http.fetch')

-- request to server
local res = fetch('http://127.0.0.1:8080', {
    content = 'foo/bar/baz',
})
-- dump response
print('RESPONSE ===')
print(format('HTTP/%.1f %d %s', res.version, res.status, res.reason))
for _, k, v in res.header:pairs() do
    print(format('%s: %s', k, v))
end
print('')
print(res.content:read())
print('')

-- $ lua ./client.lua
-- RESPONSE ===
-- HTTP/1.1 200 OK
-- Content-Length: 17
-- Content-Type: application/octet-stream
-- Date: Thu, 02 Jun 2022 23:48:17 GMT
--
-- reply foo/bar/baz
```


### Forms

The development version uses `form` 0.7.x. Pass an options table as the only
optional argument, or keep using the positional calls below.

```lua
local form = require('net.http.form')
local f = assert(form.decode('profile.name=alice', { deeply = true }))
assert(f.data.profile.name[1] == 'alice')

local n, err, timeout = req:write_form(writer, f, { deeply = true })
```

- `form.decode(chunk, opts)` accepts `chunksize` and `maxsize` for both formats.
  Omit `boundary` for URL-encoded data. Set `deeply = true` to read dotted keys
  as nested tables in `f.data`. The lookup and iteration helpers are for flat
  fields and multipart parts.
- For multipart input, set `boundary` and optionally `maxfilesize`, `filetmpl`,
  `maxparts` and `writer`. A file writer implements
  `writer:writefile(file, bytes)` and returns the number of bytes written.
  Decoded parts include disposition parameters in `part.params`. Arbitrary
  extension headers are discarded.
- `req:read_form(opts)` takes the same options but always uses Content-Type
  to determine the format and boundary. Only successful reads are cached.
  Decode and read return `form, err, timeout`. Check both failure results,
  since a multipart timeout can occur without an error.
- `req:write_form(writer, f, opts)` accepts `boundary` for multipart or `deeply`
  for URL-encoded data. The request manages buffering and Content-Length.
  The first argument is the transport writer. For `fetch`, set `content = f`
  and pass `boundary` or `deeply` directly in the fetch options.
  Use an HTTP token such as `example-boundary` when sending multipart data.
  The sender currently emits the boundary without quotes.

The positional forms are `form.decode(chunk, boundary, maxfilesize, filetmpl, chunksize)`,
`req:read_form(maxfilesize, filetmpl)` and `req:write_form(writer, f, boundary)`.
Positional decoding has no total size limit. Options default to 128 KiB
(`maxsize = math.huge` disables it). Both forms default to 1000 multipart parts.
