const { test, expect } = require('@playwright/test');
const { baseUrls } = require('./helpers/env');

test.describe('站点配置功能与兼容回归测试', () => {
  test('配置 SVG 校徽后，经典页与现代页均可见且 MIME 类型正确', async ({ page, request }) => {
    const logoRes = await request.get(`${baseUrls.standaloneNew}/site-config.php?action=logo`);
    expect(logoRes.status()).toBe(200);
    expect(logoRes.headers()['content-type']).toContain('image/svg+xml');

    await page.goto(`${baseUrls.standaloneNew}/index-classic.html`);
    const classicLogo = page.locator('.site-brand-logo').first();
    await expect(classicLogo).toBeVisible();
    await expect(classicLogo).toHaveAttribute('src', /site-config\.php\?action=logo/);

    await page.goto(`${baseUrls.standaloneNew}/index-modern.html`);
    const modernLogo = page.locator('.site-brand-logo').first();
    await expect(modernLogo).toBeVisible();
  });

  test('未配置校徽和关闭 TELEMETRY 时，校徽与最近测速表均静默隐藏且无报错', async ({ page, request }) => {
    const logoRes = await request.get(`${baseUrls.standalone}/site-config.php?action=logo`);
    expect(logoRes.status()).toBe(404);

    await page.goto(`${baseUrls.standalone}/index-classic.html`);
    await expect(page.locator('.site-brand-logo').first()).toBeHidden();
    await expect(page.locator('#recentTestsPanel')).toBeHidden();
  });

  test('经典页支持裸 IPv4/IPv6 网段标签匹配与隐私政策邮箱入口', async ({ page }) => {
    await page.goto(`${baseUrls.standaloneNew}/index-classic.html`);
    await page.waitForFunction(() => Array.isArray(window.__librespeedIpSegments) && window.__librespeedIpSegments.length === 2);

    await page.evaluate(() => {
      window.ClassicChrome.setClientIp('203.0.113.5 - ISP');
    });
    await expect(page.locator('#ip')).toContainText('203.0.113.5 - 信息中心专线');

    await page.evaluate(() => {
      window.ClassicChrome.setClientIp('2001:db8::1 - ISP');
    });
    await expect(page.locator('#ip')).toContainText('2001:db8::1 - 校园网 IPv6 单机');

    await page.locator('a.privacy').first().click();
    const policy = page.locator('#privacyPolicy');
    await expect(policy).toBeVisible();
    await expect(policy.locator('a[href="mailto:privacy@example.edu.cn"]')).toHaveText('privacy@example.edu.cn');
  });

  test('MODE=backend 同时兼容根路径与 /backend 路径', async ({ request }) => {
    for (const endpoint of ['/empty.php', '/backend/empty.php', '/backend/getIP.php']) {
      const res = await request.get(`${baseUrls.backend}${endpoint}`);
      expect(res.ok()).toBeTruthy();
    }
  });
});
