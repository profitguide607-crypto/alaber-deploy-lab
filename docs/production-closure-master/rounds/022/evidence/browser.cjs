// Ephemeral, UI-only LOCAL acceptance. No storage injection, API fixtures, or business transactions.
const fs=require('fs'),path=require('path'),crypto=require('crypto');
const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const root=path.resolve(process.env.WEB_ROOT),out=path.resolve(process.env.CLOSURE_EVIDENCE_DIR);
fs.mkdirSync(out+'/screenshots',{recursive:true});
const ORIGIN=process.env.MODE==='connected'?'http://127.0.0.1:19222':'https://round022.acceptance.test',GROUP='مجموعة قبول محلي 014';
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
 R.round=22;R.stage='configure';
 await page.goto(ORIGIN+'/#/sign-in',{waitUntil:'domcontentloaded'});await login('admin','123456789Aa');await inbox();
 const q='زبرجدقبولفحص';const a='إجابة معرفة محلية اصطناعية اثنان وعشرون';
 async function admin(){await nav('/admin/connect');await page.getByRole('button',{name:'حفظ إعدادات المساعد المحلي',exact:true}).waitFor();}
 async function question(){await inbox();await page.getByRole('button',{name:'اسأل المساعد',exact:true}).click();const field=page.getByRole('textbox',{name:/^سؤالك للمساعد المحلي/});await field.waitFor();await enter(field,q);await page.getByRole('button',{name:/^إرسال/}).first().click();const g=page.getByRole('group',{name:new RegExp('^'+q)});await g.waitFor();await page.waitForTimeout(800);return g;}
 async function close(){await page.getByRole('button',{name:'إغلاق',exact:true}).click();await page.getByRole('textbox',{name:/^سؤالك للمساعد المحلي/}).waitFor({state:'hidden'});}
 async function reveal(l){for(let i=0;i<15&&!(await l.isVisible());i++){await page.mouse.move(245,780);await page.mouse.wheel(0,600);await page.waitForTimeout(200);}await l.scrollIntoViewIfNeeded();}
 await admin();const sw=page.getByRole('switch',{name:/^تفعيل المساعد المحلي لهذه الشركة/});if(await sw.getAttribute('aria-checked')!=='true')await sw.click();await page.getByRole('button',{name:'حفظ إعدادات المساعد المحلي',exact:true}).click();await page.waitForTimeout(800);
 R.stage='create-draft';const fq=page.getByRole('textbox',{name:'السؤال',exact:true}),fa=page.getByRole('textbox',{name:'الإجابة',exact:true});await reveal(fq);await enter(fq,q);await enter(fa,a);const draft=page.getByRole('button',{name:'حفظ كمسودة',exact:true});await reveal(draft);await draft.click();const approve=page.getByRole('button',{name:'اعتماد الإجابة',exact:true});await approve.waitFor();await check('draft_created_from_ui',true);
 R.stage='draft-not-retrieved';let g=await question();await check('draft_answer_excluded',!(await g.innerText()).includes(a));await capture('01-draft-excluded');await close();
 R.stage='approved-retrieved';await admin();await reveal(approve);await approve.click();await page.getByRole('button',{name:'إلغاء اعتماد الإجابة',exact:true}).waitFor();g=await question();await check('approved_answer_returned', (await g.innerText()).includes(a));await capture('02-approved-visible');await close();
 R.stage='restricted-customer';await logout();await register({name:'عميل قبول المعرفة',contact:'faq022@example.invalid',password:'Faq-022-Test-only-password-Aa'});g=await question();await check('approved_general_faq_available_to_authenticated_customer',(await g.innerText()).includes(a));await capture('03-customer-approved-faq');await close();
 R.stage='withdraw-approval';await logout();await login('admin',OWNERPASS);await admin();const revoke=page.getByRole('button',{name:'إلغاء اعتماد الإجابة',exact:true});await reveal(revoke);await revoke.click();await approve.waitFor();await logout();await login('faq022@example.invalid','Faq-022-Test-only-password-Aa');g=await question();await check('withdrawn_answer_excluded_for_customer',!(await g.innerText()).includes(a));await capture('04-withdrawn-excluded');
 await check('no_external_requests',R.blocked.length===0);await check('no_page_errors',R.errors.length===0);await check('no_missing_assets',R.missing.length===0);R.ok=true;R.stage='done';
}catch(error){R.error=String(error);R.failure_url=page.url();try{await capture('failure');}catch{}process.exitCode=1;}
finally{fs.writeFileSync(out+'/acceptance.json',JSON.stringify(R,null,2));await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
