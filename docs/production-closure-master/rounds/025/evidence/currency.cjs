// Ephemeral, UI-only LOCAL acceptance. No storage injection, API fixtures, or business transactions.
const fs=require('fs'),path=require('path'),crypto=require('crypto');
const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const root=path.resolve(process.env.WEB_ROOT),out=path.resolve(process.env.CLOSURE_EVIDENCE_DIR);
fs.mkdirSync(out+'/screenshots',{recursive:true});
const ORIGIN=process.env.MODE==='connected'?'http://127.0.0.1:19222':'https://currency025.acceptance.test',GROUP='مجموعة قبول محلي 014';
const A={name:'عضو قبول 014',contact:'member014@example.invalid',password:'Member-014-password-Aa'},
 B={name:'حساب معزول 014',contact:'uninvited014@example.invalid',password:'Observer-014-password-Aa'};
const OWNERPASS='Owner-014-password-Aa',BEFORE='رسالة قبل قبول الدعوة 014',AFTER='رسالة العضو بعد القبول 014',REPLY='رد المالك إلى العضو 014';
const R={stage:'boot',checks:{},errors:[],missing:[],blocked:[],font_assets:[],
 baseline_commit:process.env.BUNDLE_SOURCE_COMMIT,
 main_js_sha256:crypto.createHash('sha256').update(fs.readFileSync(root+'/main.dart.js')).digest('hex'),
 limits:{local_only:true,profile:true,physical_android:false,live_sync:false,fixture_injection:false,business_transactions_created:false,actors_created_through_ui:[]}};
(async()=>{
const browser=await chromium.launch({headless:true,args:['--no-sandbox','--enable-unsafe-swiftshader']});
const ctx=await browser.newContext({viewport:{width:480,height:1050},serviceWorkers:'block',hasTouch:true});
const page=await ctx.newPage();
const externalResponses=[];
R.api=[];
page.on('response',response=>{if(new URL(response.url()).origin!==ORIGIN)externalResponses.push(response.url());});
page.on('pageerror',e=>R.errors.push(e.message));
const types={'.html':'text/html','.js':'application/javascript','.wasm':'application/wasm','.json':'application/json','.ttf':'font/ttf','.otf':'font/otf','.woff2':'font/woff2','.png':'image/png','.txt':'text/plain'};
await ctx.route('**/*',async route=>{
 const u=new URL(route.request().url());if(u.origin==="http://127.0.0.1:19221" && process.env.MODE==="connected"){R.api.push({method:route.request().method(),path:u.pathname});return route.continue();}if(u.origin!==ORIGIN){R.blocked.push(u.origin+u.pathname);return route.abort();}
 if(u.origin===ORIGIN && u.pathname.startsWith("/v1/"))return route.abort();
 const p=path.resolve(root,decodeURIComponent(u.pathname).replace(/^\/+/, '')||'index.html');
 if(!p.startsWith(root+'/')||!fs.existsSync(p)){R.missing.push(u.pathname);return route.fulfill({status:404,body:'missing'});}
 if(p.includes('NotoEmoji'))R.font_assets.push(u.pathname);
 await route.fulfill({body:fs.readFileSync(p),contentType:types[path.extname(p)]||'application/octet-stream'});
});
async function check(k,v){R.checks[k]=!!v;if(!v)throw Error(k);}
async function capture(n){fs.writeFileSync(out+'/'+n+'-aria.txt',await page.locator('body').ariaSnapshot());await page.screenshot({path:out+'/screenshots/'+n+'.png'});}
async function nav(route){await page.evaluate(p=>location.hash=p,route);await page.waitForTimeout(1000);}
async function enter(l,v){await l.click();await page.waitForTimeout(150);await l.fill(v);await page.waitForTimeout(200);if(await l.inputValue()!==v)throw Error('UI input lost');}
async function back(){await page.getByRole('button',{name:/^(رجوع|Back|الرجوع)$/}).first().click();await page.waitForTimeout(700);}
async function logout(){
 if(await page.getByRole('button',{name:/^(رجوع|Back|الرجوع)$/}).count())await back();
 await nav('/account');const button=page.getByRole('button',{name:'تسجيل الخروج',exact:true});
 for(let i=0;i<12 && !(await button.count());i++){await page.mouse.move(240,750);await page.mouse.wheel(0,500);await page.waitForTimeout(250);}
 await button.click();await page.waitForTimeout(900);
 await nav('/sign-in');await page.getByRole('textbox',{name:'الهاتف أو البريد',exact:true}).waitFor();
}
async function register(person){
 await nav('/register');await page.getByRole('textbox',{name:'الاسم',exact:true}).waitFor();
 await enter(page.getByRole('textbox',{name:'الاسم',exact:true}),person.name);
 await enter(page.getByRole('textbox',{name:'الهاتف أو البريد',exact:true}),person.contact);
 await enter(page.getByRole('textbox',{name:'كلمة المرور',exact:true}),person.password);
 await page.getByRole('button',{name:'إنشاء حساب',exact:true}).click();
 await page.waitForURL(/#\/(catalog|account)/,{timeout:45000});
 R.limits.actors_created_through_ui.push(person.name);
}
async function login(contact,password){
 await nav('/sign-in');const id=page.getByRole('textbox',{name:'الهاتف أو البريد',exact:true});await id.waitFor();
 const remember=page.getByRole('checkbox');if(await remember.count() && await remember.getAttribute('aria-checked')==='true')await remember.click();
 await enter(id,contact);await enter(page.getByRole('textbox',{name:'كلمة المرور',exact:true}),password);
 await page.getByRole('button',{name:'تسجيل الدخول',exact:true}).click();
 await page.waitForURL(/#\/(change-password|catalog)/,{timeout:45000});
 if(page.url().includes('change-password')){
  const fields=page.getByRole('textbox'),n=await fields.count();
  if(n===3)await enter(fields.nth(0),password);
  await enter(fields.nth(n-2),OWNERPASS);await enter(fields.nth(n-1),OWNERPASS);
  await page.getByRole('button').filter({hasText:/حفظ|تغيير|تأكيد/}).last().click();
  await page.waitForURL(/#\/catalog/,{timeout:45000});
 }
}
async function inbox(){
 await nav('/messages');
 const create=page.getByRole('button',{name:'محادثة أو مجموعة جديدة',exact:true});
 const company=page.getByRole('button',{name:/^الشركة/});
 await create.or(company).first().waitFor({timeout:15000});
 if(!(await create.count())){
  await company.click();const items=page.getByRole('menuitem');await items.first().waitFor();
  if(await items.count()!==1)throw Error('Expected exactly one authorized company in the fresh workspace');
  await items.first().click();
 }
 await create.waitFor({timeout:15000});
}
async function send(text){const field=page.getByRole('textbox',{name:/^اكتب رسالة/});await enter(field,text);await page.getByRole('button',{name:/^إرسال الرسالة/}).click();await page.getByText(text,{exact:true}).waitFor({timeout:15000});await page.waitForTimeout(350);}

try {
 R.stage='currency-ui';await page.goto(ORIGIN+'/#/sign-in',{waitUntil:'domcontentloaded'});await login('admin','123456789Aa');await inbox();await nav('/admin/currencies');
 const add=page.getByRole('button',{name:'إضافة عملة جديدة',exact:true});await add.waitFor();await add.scrollIntoViewIfNeeded();await add.click();
 await enter(page.getByRole('textbox',{name:/^رمز العملة/}),'ZXT');await enter(page.getByRole('textbox',{name:'اسم العملة بالعربية',exact:true}),'عملة فحص الواجهة');await enter(page.getByRole('textbox',{name:'اسم العملة بالإنجليزية',exact:true}),'UI Currency Probe');
 await page.getByRole('button',{name:'حفظ تعريف العملة',exact:true}).click();const edit=page.getByRole('button',{name:'تعديل أسماء ZXT',exact:true});await edit.waitFor();await check('new_currency_visible',true);await edit.scrollIntoViewIfNeeded();await edit.click();
 const code=page.getByRole('textbox',{name:/^رمز العملة/});await check('currency_code_immutable',await code.isDisabled());await enter(page.getByRole('textbox',{name:'اسم العملة بالعربية',exact:true}),'عملة فحص معدلة');await enter(page.getByRole('textbox',{name:'اسم العملة بالإنجليزية',exact:true}),'Renamed Probe');await capture('01-edit-names');
 await page.getByRole('button',{name:'حفظ تعريف العملة',exact:true}).click();await page.getByRole('group',{name:/^ZXT — عملة فحص معدلة/}).waitFor();await check('edited_names_visible',true);await page.reload({waitUntil:'domcontentloaded'});await page.getByRole('button',{name:'تسجيل الدخول',exact:true}).waitFor();await login('admin',OWNERPASS);await nav('/admin/currencies');await edit.waitFor();await page.getByRole('group',{name:/^ZXT — عملة فحص معدلة/}).waitFor();await check('definition_persists_after_reload',true);await capture('02-definition-persisted');
 await check('no_external_requests',R.blocked.length===0);await check('no_page_errors',R.errors.length===0);await check('no_missing_assets',R.missing.length===0);R.ok=true;R.stage='done';
}catch(error){R.error=String(error);try{await capture('failure');}catch{}process.exitCode=1;}
finally{fs.writeFileSync(out+'/acceptance.json',JSON.stringify(R,null,2));await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
