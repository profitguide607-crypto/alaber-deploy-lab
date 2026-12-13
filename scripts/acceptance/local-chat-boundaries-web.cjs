// Current-source compiled UI only: ephemeral browser, no API/DB fixtures.
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const root = path.resolve(process.env.WEB_ROOT), out = path.resolve(process.env.CLOSURE_EVIDENCE_DIR);
fs.mkdirSync(path.join(out, 'screenshots'), {recursive:true});
const origin = 'https://local-chat.acceptance.test';
const R = {stage:'boot', checks:{}, errors:[], missing:[], blocked:[],
  source_commit:process.env.BUNDLE_SOURCE_COMMIT,
  main_js_sha256:crypto.createHash('sha256').update(fs.readFileSync(path.join(root,'main.dart.js'))).digest('hex'),
  limits:{profile_build:true, optimization:0, local_only:true, physical_android:false,
    external_sync:false, business_transactions_created:false, fixture_injection:false}};
(async () => {
  const browser = await chromium.launch({headless:true,args:['--no-sandbox','--enable-unsafe-swiftshader']});
  const context = await browser.newContext({viewport:{width:430,height:1050},serviceWorkers:'block'});
  const page = await context.newPage();
  page.on('pageerror', e => R.errors.push(e.message));
  const types={'.html':'text/html','.js':'application/javascript','.json':'application/json','.wasm':'application/wasm','.ttf':'font/ttf','.otf':'font/otf','.woff2':'font/woff2','.png':'image/png'};
  await page.route('**/*', async route => {
    const u = new URL(route.request().url());
    if(u.origin !== origin) {R.blocked.push(u.origin+u.pathname);return route.abort();}
    const p = path.resolve(root, decodeURIComponent(u.pathname).replace(/^\/+/, '') || 'index.html');
    if(!p.startsWith(root+'/') || !fs.existsSync(p)) {R.missing.push(u.pathname);return route.fulfill({status:404,body:'missing'});}
    return route.fulfill({body:fs.readFileSync(p),contentType:types[path.extname(p)] || 'application/octet-stream'});
  });
  async function capture(name) {
    fs.writeFileSync(path.join(out,name+'-aria.txt'),await page.locator('body').ariaSnapshot());
    await page.screenshot({path:path.join(out,'screenshots',name+'.png')});
  }
  async function enter(locator, value) {
    await locator.click();await page.waitForTimeout(180);await locator.fill(value);
    await page.waitForTimeout(250);
    if(await locator.inputValue()!==value)throw Error('UI input did not retain value');
  }
  async function check(name, condition) {R.checks[name]=!!condition;if(!condition)throw Error(name);}
  async function nav(hash) {await page.evaluate(h=>location.hash=h, hash);await page.waitForTimeout(1800);}
  async function back() {
    const buttons=page.getByRole('button',{name:/^(Back|رجوع|الرجوع)$/});
    await buttons.first().waitFor({timeout:10000});
    await buttons.first().click();
    await page.waitForTimeout(1200);
  }
  try {
    R.stage='login';
    await page.goto(origin+'/#/sign-in',{waitUntil:'domcontentloaded'});
    await page.getByRole('textbox',{name:'الهاتف أو البريد',exact:true}).waitFor({timeout:60000});
    const remember=page.getByRole('checkbox');
    if(await remember.getAttribute('aria-checked')==='true') await remember.click();
    await enter(page.getByRole('textbox',{name:'الهاتف أو البريد',exact:true}), 'admin');
    await enter(page.getByRole('textbox',{name:'كلمة المرور',exact:true}), '123456789Aa');
    await page.getByRole('button',{name:'تسجيل الدخول',exact:true}).click();
    await page.waitForURL(/#\/(change-password|catalog)/,{timeout:60000});
    if(page.url().includes('/change-password')) {
      const fields=page.getByRole('textbox'), count=await fields.count();
      if(count===3) await enter(fields.nth(0), '123456789Aa');
      await enter(fields.nth(count-2), 'Local-ui-round013-Pass-2026');
      await enter(fields.nth(count-1), 'Local-ui-round013-Pass-2026');
      await page.getByRole('button').filter({hasText:/حفظ|تغيير|تأكيد/}).last().click();
      await page.waitForURL(/#\/catalog/,{timeout:60000});
    }
    await check('owner_signed_in',page.url().includes('/catalog'));
    R.stage='assistant-settings';
    await nav('/admin/connect');
    const enable=page.getByRole('switch',{name:/^تفعيل المساعد المحلي لهذه الشركة/});
    if(await enable.getAttribute('aria-checked')!=='true')await enable.click();
    await page.getByRole('button',{name:'حفظ إعدادات المساعد المحلي',exact:true}).click();
    await page.waitForTimeout(800);
    R.stage='local-chat-boundaries';
    await nav('/messages');
    const archived=page.getByRole('button',{name:'محادثة المساعد المحفوظة',exact:true});
    await archived.click();
    await page.getByRole('textbox',{name:/^اكتب رسالة/}).waitFor();
    await check('no_binary_upload_in_local',await page.getByRole('button',{name:/إرفاق صورة أو PDF/}).count()===0);
    await check('explicit_device_only_notice',await page.getByText('سجل محفوظ على هذا الجهاز فقط • لا إرسال لجهاز آخر',{exact:true}).count()===1);
    const settings=page.getByRole('button',{name:'إعدادات المحادثة',exact:true});
    await settings.click();
    const mute=page.getByRole('switch',{name:/^كتم هذه المحادثة/});
    if(await mute.getAttribute('aria-checked')!=='true')await mute.click();
    const sound=page.getByRole('switch',{name:/^صوت الإرسال والاستقبال/});
    if(await sound.getAttribute('aria-checked')!=='false')await sound.click();
    await page.getByRole('button',{name:'سياسة الاحتفاظ بالسجل',exact:true}).click();
    await page.getByRole('button',{name:'فهمت',exact:true}).waitFor();
    await check('retention_policy_visible',await page.getByRole('button',{name:'فهمت',exact:true}).count()===1);
    await page.getByRole('button',{name:'فهمت',exact:true}).click();
    await page.getByRole('button',{name:'إغلاق',exact:true}).click();
    await back();await archived.click();await settings.click();
    await check('muted_persists',await mute.getAttribute('aria-checked')==='true');
    await check('sound_off_persists',await sound.getAttribute('aria-checked')==='false');
    await capture('01-local-notification-preferences');
    await page.getByRole('button',{name:'إغلاق',exact:true}).click();await back();
    R.stage='assistant-local-privacy';
    await page.getByRole('button',{name:'اسأل المساعد',exact:true}).click();
    const question='متى الدوام في المتجر';
    await enter(page.getByRole('textbox',{name:/^سؤالك للمساعد المحلي/}),question);
    await page.getByRole('button',{name:'إرسال',exact:true}).click();
    await page.getByRole('group',{name:new RegExp('^'+question)}).waitFor();
    await check('local_assistant_answer_visible',await page.getByRole('group',{name:new RegExp('^'+question)}).count()===1);
    const clear=page.getByRole('button',{name:'مسح العرض فقط — السجل محفوظ',exact:true});
    await clear.click();
    await page.getByRole('group',{name:new RegExp('^'+question)}).waitFor({state:'hidden'});
    await check('clear_only_removes_visible_exchange',await page.getByRole('group',{name:new RegExp('^'+question)}).count()===0);
    await capture('02-assistant-view-cleared');
    await page.getByRole('button',{name:'إغلاق',exact:true}).click();
    R.stage='company-provisioning';
    await nav('/admin/companies');
    await page.getByRole('button',{name:'إضافة شركة',exact:true}).click();
    await page.getByText('إضافة شركة ميزة مدفوعة',{exact:true}).waitFor();
    await check('second_company_provisioning_requires_license',await page.getByText(/شهر التجربة يشمل شركة واحدة/).count()===1);
    R.limits.cross_company_ui='not tested: second company requires eligible license';
    await capture('03-company-license-boundary');
    await check('no_page_errors',R.errors.length===0);
    await check('no_external_requests',R.blocked.length===0);
    await check('no_missing_assets',R.missing.length===0);
    R.stage='done';R.ok=true;
  } catch(e) {
    R.error=String(e);R.failure_url=page.url();await capture('failure');process.exitCode=1;
  } finally {
    fs.writeFileSync(path.join(out,'acceptance.json'),JSON.stringify(R,null,2));await browser.close();
  }
})().catch(e=>{console.error(e);process.exitCode=1;});
