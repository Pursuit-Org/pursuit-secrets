// Only generated data and the disposable local container from check.sh.
const assert = require('node:assert/strict')
const { randomUUID } = require('node:crypto')
const { execFileSync } = require('node:child_process')
const { chromium } = require('playwright-core')
const [origin, container] = process.argv.slice(2)
assert.match(origin, /^http:\/\/127\.0\.0\.1:\d+$/)
assert.match(container, /^[a-f0-9]{64}$/)

async function check(browser) {
    const text = randomUUID()
    const password = randomUUID()
    const file = Buffer.from('Pursuit test attachment')
    let restarted = origin
    const errors = []
    const context = await browser.newContext()
    context.on('weberror', event => errors.push(event.error().message))
    await context.route('**/*', route => {
        const request = route.request()
        if (![origin, restarted].includes(new URL(request.url()).origin) ||
            [text, password].some(value => request.postData()?.includes(value))) {
            errors.push('Unexpected external request or cleartext upload')
            return route.abort()
        }
        return route.continue()
    })
    context.setDefaultTimeout(15000)
    const sender = await context.newPage()
    await sender.goto(origin)
    await sender.fill('#message', text)
    assert(await sender.isChecked('#burnafterreading'))
    assert.equal(await sender.inputValue('#pasteExpiration'), '1day')
    await sender.fill('#passwordinput', password)
    await sender.setInputFiles('#file', { name: 'test.txt', mimeType: 'text/plain', buffer: file })
    await sender.click('#message')
    await sender.click('#sendbutton')
    await sender.waitForSelector('#pastesuccess')
    const link = sender.url()
    assert.equal(new URL(link).origin, origin)
    assert(new URL(link).hash.length > 1)
    execFileSync('docker', ['restart', container])
    restarted = 'http://' + execFileSync('docker', ['port', container, '8080/tcp']).toString().trim()
    assert.match(restarted, /^http:\/\/127\.0\.0\.1:\d+$/)
    execFileSync('curl', ['-fsS', '--retry', '10', '--retry-all-errors', '--retry-delay', '1', restarted])
    const reader = await context.newPage()
    await reader.goto(link.replace(origin, restarted))
    await reader.click('#loadconfirm-open-now')
    await reader.fill('#passworddecrypt', password)
    await reader.click('#passwordform button[type=submit]')
    await reader.getByText(text, {exact: true}).first().waitFor()
    const [download] = await Promise.all([
        reader.waitForEvent('download'),
        reader.locator('#attachment a[download]').first().click()
    ])
    assert.deepEqual(require('node:fs').readFileSync(await download.path()), file)
    const response = await context.request.get(restarted + '/' + new URL(link).search, {
        headers: { 'X-Requested-With': 'JSONHttpRequest' }
    })
    assert.equal((await response.json()).status, 1)
    assert.deepEqual(errors, [])
    console.log('PASS: default expiry/burn, restart, confirmation, password, attachment, single use')
}

;(async () => {
    const browser = await chromium.launch({ executablePath: process.env.CHROME_BIN })
    try { await check(browser) } finally { await browser.close() }
})().catch(error => { console.error(error); process.exitCode = 1 })
