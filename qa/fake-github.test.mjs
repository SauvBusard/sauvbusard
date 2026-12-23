import { test } from 'node:test'
import assert from 'node:assert/strict'
import { startFakeGithub } from './fake-github.mjs'

test('fake GitHub records the media branch, files and issues with summarized files', async () => {
  const { server, port } = await startFakeGithub()
  const base = `http://127.0.0.1:${port}/repos/SauvBusard/sauvbusard`
  const call = (method, path, body) =>
    fetch(`${base}${path}`, { method, headers: { authorization: 'Bearer t' }, body: body && JSON.stringify(body) })
  try {
    assert.equal((await call('GET', '/git/ref/heads/feedback-media')).status, 404)
    assert.equal((await call('POST', '/git/trees', { tree: [] })).status, 201)
    assert.equal((await call('POST', '/git/commits', { parents: [] })).status, 201)
    assert.equal((await call('POST', '/git/refs', { ref: 'refs/heads/feedback-media' })).status, 201)
    assert.equal((await call('GET', '/git/ref/heads/feedback-media')).status, 200)
    const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe1]), Buffer.from('Exif\0\0rest', 'latin1')])
    const put = await call('PUT', '/contents/2026/12/x/1.jpg', { message: 'm', content: jpeg.toString('base64'), branch: 'feedback-media' })
    assert.equal(put.status, 201)
    const issue = await call('POST', '/issues', { title: 't', body: 'b', labels: ['feedback', 'bug', 'app'] })
    assert.deepEqual(await issue.json(), { number: 1, html_url: 'https://github.com/SauvBusard/sauvbusard/issues/1' })
    assert.equal((await call('PATCH', '/issues/1', { body: 'b2' })).status, 200)
    await fetch(`http://127.0.0.1:${port}/__fail/1`, { method: 'POST' })
    assert.equal((await call('POST', '/issues', {})).status, 502)
    const recorded = await (await fetch(`http://127.0.0.1:${port}/__requests`)).json()
    assert.equal(recorded.length, 9)
    const file = recorded[5]
    assert.equal(file.authorization, 'Bearer t')
    assert.equal(file.body.branch, 'feedback-media')
    assert.equal(file.body.content_bytes, jpeg.length)
    assert.equal(file.body.content_has_exif, true)
    assert.ok(file.body.content_magic.startsWith('ffd8'))
    assert.equal(file.body.content, undefined)
    assert.deepEqual(recorded[6].body.labels, ['feedback', 'bug', 'app'])
    assert.equal(recorded[7].method, 'PATCH')
    await fetch(`http://127.0.0.1:${port}/__requests`, { method: 'DELETE' })
    assert.deepEqual(await (await fetch(`http://127.0.0.1:${port}/__requests`)).json(), [])
  } finally {
    server.close()
  }
})
