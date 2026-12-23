import { test } from 'node:test'
import assert from 'node:assert/strict'
import { startFakeGithub } from './fake-github.mjs'

test('fake GitHub records contents and issues with summarized files', async () => {
  const { server, port } = await startFakeGithub()
  const base = `http://127.0.0.1:${port}`
  try {
    const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe1]), Buffer.from('Exif\0\0rest', 'latin1')])
    const put = await fetch(`${base}/repos/SauvBusard/retours/contents/media/2026/12/x/1.jpg`, {
      method: 'PUT',
      headers: { authorization: 'Bearer t' },
      body: JSON.stringify({ message: 'm', content: jpeg.toString('base64') }),
    })
    assert.equal(put.status, 201)
    assert.equal((await put.json()).content.html_url, 'https://github.com/SauvBusard/retours/blob/main/media/2026/12/x/1.jpg')
    const issue = await fetch(`${base}/repos/SauvBusard/retours/issues`, {
      method: 'POST',
      body: JSON.stringify({ title: 't', body: 'b', labels: ['bug', 'app'] }),
    })
    assert.deepEqual(await issue.json(), { number: 1, html_url: 'https://github.com/SauvBusard/retours/issues/1' })
    await fetch(`${base}/__fail/1`, { method: 'POST' })
    assert.equal((await fetch(`${base}/repos/SauvBusard/retours/issues`, { method: 'POST', body: '{}' })).status, 502)
    const recorded = await (await fetch(`${base}/__requests`)).json()
    assert.equal(recorded.length, 3)
    assert.equal(recorded[0].authorization, 'Bearer t')
    assert.equal(recorded[0].body.content_bytes, jpeg.length)
    assert.equal(recorded[0].body.content_has_exif, true)
    assert.ok(recorded[0].body.content_magic.startsWith('ffd8'))
    assert.equal(recorded[0].body.content, undefined)
    assert.deepEqual(recorded[1].body.labels, ['bug', 'app'])
    await fetch(`${base}/__requests`, { method: 'DELETE' })
    assert.deepEqual(await (await fetch(`${base}/__requests`)).json(), [])
  } finally {
    server.close()
  }
})
