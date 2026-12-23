import assert from 'node:assert/strict'
import { test } from 'node:test'
import { pickLogo } from './logo.mjs'

test('the product icon wins over the icons of others', () => {
  assert.equal(pickLogo(['web/icons/github.svg', 'web/icons/dokploy.svg']), null)
  assert.equal(pickLogo(['clients/a/assets/favicon.svg', 'site/assets/logo.svg', 'site/assets/favicon-32.png']), 'site/assets/logo.svg')
  assert.equal(pickLogo(['spikes/app/res/mipmap-hdpi/ic_launcher.webp', 'design/logo/monitauto-icon.svg', 'design/logo/monitauto-logo.svg']), 'design/logo/monitauto-icon.svg')
  assert.equal(pickLogo(['web/public/favicon.svg', 'web/public/icon-192.png']), 'web/public/icon-192.png')
  assert.equal(pickLogo(['docs/brand/banner.png', 'docs/brand/avatar.svg']), 'docs/brand/avatar.svg')
})
