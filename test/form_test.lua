require('luacov')
local testcase = require('testcase')
local assert = require('assert')
local new_reader = require('net.http.reader').new
local new_form = require('net.http.form').new
local decode_form = require('net.http.form').decode

function testcase.new()
    -- test that create new instance of net.http.form
    local m = assert(new_form())
    assert.match(tostring(m), '^net.http.form: ', false)
end

function testcase.decode_urlencoded()
    local data
    local reader = new_reader({
        read = function(self, n)
            if self.err then
                return nil, self.err
            elseif #data > 0 then
                local s = string.sub(data, 1, n)
                data = string.sub(data, n + 1)
                return s
            end
        end,
    })

    -- test that read from application/x-www-form-urlencoded content
    data = 'foo=bar&foo&foo=baz&qux=quux'
    local form, err = assert(decode_form(reader))
    assert.equal(data, '')
    assert.match(form, '^net.http.form: ', false)
    assert.is_nil(err)
    assert.equal(form.data, {
        foo = {
            'bar',
            '',
            'baz',
        },
        qux = {
            'quux',
        },
    })

    -- test that return err
    data = 'foo=bar&foo&foo=b%az&qux=quux'
    form, err = decode_form(reader)
    assert.is_nil(form)
    assert.match(err.type, '^form.urlencoded.decode', false)
end

function testcase.decode_multipart()
    local data
    local reader = new_reader({
        read = function(self, n)
            if self.err then
                return nil, self.err
            elseif #data > 0 then
                local s = string.sub(data, 1, n)
                data = string.sub(data, n + 1)
                return s
            end
        end,
    })

    -- test that read from multipart/form-data content
    data = table.concat({
        '--test_boundary',
        'X-Example: example header1',
        'X-Example: example header2',
        'Content-Disposition: form-data; name="foo"; filename="bar.txt"',
        '',
        'bar file',
        '--test_boundary',
        'Content-Disposition: form-data; name="foo"',
        '',
        'hello world',
        '--test_boundary',
        'Content-Disposition: form-data; name="foo"; filename="baz.txt"',
        '',
        'baz file',
        '--test_boundary',
        'Content-Disposition: form-data; name="qux"',
        '',
        'qux',
        '--test_boundary',
        'Content-Disposition: form-data; name="qux"',
        '',
        '',
        '--test_boundary--',
        '',
    }, '\r\n')
    local form = assert(decode_form(reader, 'test_boundary'))
    assert.equal(data, '')
    assert.match(form, '^net.http.form: ', false)
    assert.contains(form.data.foo[1], {
        name = 'foo',
        params = {
            name = 'foo',
            filename = 'bar.txt',
        },
        header = {
            ['content-disposition'] = {
                'form-data; name="foo"; filename="bar.txt"',
            },
        },
        filename = 'bar.txt',
    })
    assert.is_nil(form.data.foo[1].header['x-example'])
    assert.equal(form.data.foo[1].file:read('*a'), 'bar file')
    assert.equal(form.data.foo[2], {
        name = 'foo',
        params = {
            name = 'foo',
        },
        header = {
            ['content-disposition'] = {
                'form-data; name="foo"',
            },
        },
        data = 'hello world',
    })
    assert.contains(form.data.foo[3], {
        name = 'foo',
        params = {
            name = 'foo',
            filename = 'baz.txt',
        },
        header = {
            ['content-disposition'] = {
                'form-data; name="foo"; filename="baz.txt"',
            },
        },
        filename = 'baz.txt',
    })
    assert.equal(form.data.foo[3].file:read('*a'), 'baz file')
    assert.equal(form.data.qux, {
        {
            name = 'qux',
            params = {
                name = 'qux',
            },
            header = {
                ['content-disposition'] = {
                    'form-data; name="qux"',
                },
            },
            data = 'qux',
        },
        {
            name = 'qux',
            params = {
                name = 'qux',
            },
            header = {
                ['content-disposition'] = {
                    'form-data; name="qux"',
                },
            },
            data = '',
        },
    })
end


function testcase.decode_urlencoded_options()
    local opts = {
        deeply = true,
        chunksize = 2,
        maxsize = 8,
    }
    local form = assert(decode_form('a.b=test', opts))
    assert.equal(form.data.a.b[1], 'test')
    assert.is_nil(form.boundary)
    assert.equal(opts, {
        deeply = true,
        chunksize = 2,
        maxsize = 8,
    })
    local value = string.rep('a', 128 * 1024)
    assert.equal(assert(decode_form('x=' .. value)):get('x'), value)
    local result, err = decode_form('x=' .. value, {})
    assert.is_nil(result)
    assert.match(tostring(err), 'exceeds maxsize')
end

function testcase.decode_multipart_limits_and_writer()
    local data = table.concat({
        '--a b',
        'Content-Disposition: form-data; name="x"',
        '',
        'text',
        '--a b',
        'Content-Disposition: form-data; name="f"; filename="f.txt"',
        '',
        'file',
        '--a b--',
    }, '\r\n')
    local opts = {
        boundary = 'a b',
        maxparts = 2,
        maxfilesize = 4,
        maxsize = #data,
    }
    local form = assert(decode_form(data, opts))
    assert.equal(form.boundary, 'a b')
    assert.equal(form.data.f[1].file:read('*a'), 'file')
    for key, limit in pairs({
        maxfilesize = 3,
        maxparts = 1,
        maxsize = #data - 1,
    }) do
        local result, err = decode_form(data, {
            boundary = 'a b',
            [key] = limit,
        })
        assert.is_nil(result)
        assert(err)
    end

    opts.writer = {
        writefile = function()
            return nil, nil, true
        end,
    }
    local result, err, timeout = decode_form(data, opts)
    assert.is_nil(result)
    assert.is_nil(err)
    assert.is_true(timeout)
    assert.match(assert.throws(decode_form, data, opts, nil),
                 'boundary must be string')
end

function testcase.decode_multipart_reader_timeout()
    local reader = {
        read = function()
            return nil, nil, true
        end,
    }
    local form, err, timeout = decode_form(reader, 'boundary')
    assert.is_nil(form)
    assert.is_nil(err)
    assert.is_true(timeout)
end
