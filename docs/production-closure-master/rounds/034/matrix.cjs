// Ephemeral, UI-only LOCAL acceptance. No storage injection, API fixtures, or business transactions.
const fs=require('fs'),path=require('path'),crypto=require('crypto');
const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const root=path.resolve(process.env.WEB_ROOT),out=path.resolve(process.env.CLOSURE_EVIDENCE_DIR);
fs.mkdirSync(out+'/screenshots',{recursive:true});
const ORIGIN=process.env.MODE==='connected'?'http://127.0.0.1:19222':'https://round033.acceptance.test',GROUP='مجموعة قبول محلي 014';
const A={name:'عضو قبول 014',contact:'member014@example.invalid',password:'Member-014-password-Aa'},
 B={name:'حساب معزول 014',contact:'uninvited014@example.invalid',password:'Observer-014-password-Aa'};
const OWNERPASS='Owner-014-password-Aa',BEFORE='رسالة قبل قبول الدعوة 014',AFTER='رسالة العضو بعد القبول 014',REPLY='رد المالك إلى العضو 014';
const R={stage:'boot',checks:{},errors:[],missing:[],blocked:[],font_assets:[],
 baseline_commit:process.env.BUNDLE_SOURCE_COMMIT,
 main_js_sha256:crypto.createHash('sha256').update(fs.readFileSync(root+'/main.dart.js')).digest('hex'),
 limits:{local_only:true,profile:true,physical_android:false,live_sync:false,fixture_injection:false,business_transactions_created:false,actors_created_through_ui:[]}};
(async()=>{
const browser=await chromium.launch({headless:true,args:['--no-sandbox','--enable-unsafe-swiftshader']});
const ctx=await browser.newContext({viewport:{width:Number(process.env.QA_WIDTH),height:1050},serviceWorkers:'block',hasTouch:true});
const page=await ctx.newPage();
const externalResponses=[];
R.api=[];
R.localFontResponses=[];
page.on("response",response=>{const url=new URL(response.url());if(url.origin===ORIGIN&&url.pathname.startsWith("/font-fallback/")&&url.pathname.endsWith(".woff2"))R.localFontResponses.push({path:url.pathname,status:response.status()});});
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
 const lang=process.env.LANG_CASE;const en=lang==='en';
 const contact=en?'Phone or email':'الهاتف أو البريد';
 const sign=en?'Sign in':'تسجيل الدخول';
 const customer={name:'عميل قبول 031 QA',contact:'round033@example.invalid',password:'Local-Test-027-Customer-Aa'};
 R.stage='boot';R.language=lang;R.roles={};R.platform='Chromium / compiled web / LOCAL';R.viewport={width:Number(process.env.QA_WIDTH),height:1050};R.method='browser automation exercising visual UI, no human/device acceptance';R.cases=[];
 await page.goto(ORIGIN+'/#/sign-in',{waitUntil:'domcontentloaded'});
 if(en)await page.getByRole('button',{name:'English',exact:true}).click();
 async function fields(){await page.getByRole('textbox',{name:contact,exact:true}).waitFor();}
 async function scrollFind(l){for(let i=0;i<15&&!(await l.count());i++){await page.mouse.move(Math.min(310,Number(process.env.QA_WIDTH)-25),700);await page.mouse.wheel(0,530);await page.waitForTimeout(160);}await l.first().waitFor();}
 async function logoutLocalized(){await nav('/account');const b=page.getByRole('button',{name:/^(تسجيل الخروج|Sign out|Log out)$/i});await scrollFind(b);await b.first().click();await nav('/sign-in');await fields();}
 async function snapshot(role){
  await nav('/account');const txt=page.getByRole('button',{name:en?/^Notifications View/:/^صندوق الإشعارات عرض/});await scrollFind(txt);
  const first=await page.locator('body').ariaSnapshot();
  await capture(lang+'-'+role);
  const sections=[first];
  for(let i=0;i<7;i++){await page.mouse.move(Math.min(310,Number(process.env.QA_WIDTH)-25),700);await page.mouse.wheel(0,475);await page.waitForTimeout(150);sections.push(await page.locator('body').ariaSnapshot());}
  const combined=[...new Set(sections.join('\n').split('\n'))].join('\n');
  fs.writeFileSync(out+'/'+lang+'-'+role+'-scroll-aria.txt',combined);
  await check(role+'_localized_notifications',first.includes(en?'Notifications':'صندوق الإشعارات'));
  await check(role+'_no_internal_permission_label',!/لا تغي[ّ]?ر الصلاحيات|does not change permissions|screen:[a-z_]+|local-customer:|local-account:/.test(combined));
  const mixed=en&&/الرسائل وخدمة العملاء|تغيير كلمة المرور|وضع التشغيل والمزامنة/.test(combined);
  R.roles[role]={mixed_language_observed:mixed};
  R.cases.push({id:'account-'+role,role,steps:['Enter using '+role+' UI','Open account','Review notifications and labels while scrolling'],expected:'localized notifications, no internal permission IDs, all visible system labels match selected locale',actual:{localized_notifications:true,internal_permission_label:false,mixed_language_observed:mixed},status:mixed?'copy_gap':'pass',screenshot:'screenshots/'+lang+'-'+role+'.png'});
  if(role==='customer')await check('customer_display_name_clean',combined.includes(customer.name));
 }
 R.stage='guest';await fields();await page.getByRole('button',{name:/دخول كعميل|Enter as customer|Continue as guest|Guest access|Browse as guest|Sign in as guest/i}).first().click();await page.waitForURL(/catalog|account/);await snapshot('guest');await logoutLocalized();
 R.stage='owner';if(!en)await login('admin','123456789Aa');else {
  await fields();await enter(page.getByRole('textbox',{name:contact,exact:true}),'admin');await enter(page.getByRole('textbox',{name:'Password',exact:true}),'123456789Aa');await page.getByRole('button',{name:sign,exact:true}).click();await page.waitForURL(/change-password|catalog/);
  if(page.url().includes('change-password')){const f=page.getByRole('textbox');const n=await f.count();if(n===3)await enter(f.nth(0),'123456789Aa');await enter(f.nth(n-2),OWNERPASS);await enter(f.nth(n-1),OWNERPASS);await page.getByRole('button',{name:/Save|Change password|حفظ|تغيير/i}).last().click();await page.waitForURL(/catalog/);}
 }
 R.stage='company-provision';await nav('/admin/companies');
 const companyName=en?'Company 1':'الشركة 1';
 const existing=page.getByRole('button',{name:/الشركة 1|Company 1/});await existing.first().waitFor();await capture('company-existing');R.checks.company_existing_visible_to_owner=true;
 await logoutLocalized();
 async function selectCompany(){
  await nav('/catalog');
  const picker=page.getByRole('button',{name:en?/Select company|Choose company|Company 1/i:/اختر الشركة|اختيار الشركة|الشركة 1/});
  await scrollFind(picker);await picker.first().click();
  const choice=page.getByRole('menuitem',{name:companyName+' · YER',exact:true});await choice.last().click();await capture('company-selected');R.checks.company_visible_to_customer_and_selected=true;
 }

 R.stage='customer';if(!en)await register(customer);else {
  await nav('/register');await enter(page.getByRole('textbox',{name:'Name',exact:true}),customer.name);await enter(page.getByRole('textbox',{name:contact,exact:true}),customer.contact);await enter(page.getByRole('textbox',{name:'Password',exact:true}),customer.password);await page.getByRole('button',{name:'Create account',exact:true}).click();await page.waitForURL(/catalog|account/);}
 await snapshot('customer');
 if(process.env.SELECT_COMPANY==='1'){R.stage='company-select';await selectCompany();}
 R.stage='address';await nav('/account');
 const addresses=page.getByRole('button',{name:en?'Delivery addresses':'عناوين التسليم',exact:true});await scrollFind(addresses);await addresses.first().click();
 const add=page.getByRole('button',{name:en?'Add address':'إضافة عنوان',exact:true});await scrollFind(add);await add.first().click();
 const save=page.getByRole('button',{name:en?'Save':'حفظ',exact:true});const field=page.getByRole('textbox',{name:en?'Recipient':'المستلم',exact:true});await save.waitFor();await field.waitFor();await save.click();
 await check('blank_address_remains_open',await field.isVisible());
 const text=await page.locator('body').ariaSnapshot();fs.writeFileSync(out+'/address-validation-aria.txt',text);await check('address_validation_feedback', (text.match(en?/Recipient/g:/المستلم/g)||[]).length>=2);
 await capture('address-invalid');
 R.cases.push({id:'address-empty',role:'customer',steps:['Open add address','Submit empty form'],expected:'Validation feedback is visible and dialog stays open',actual:'Validation feedback captured; editor stayed open',status:'pass',screenshot:'screenshots/address-invalid.png'});
 await page.getByRole('button',{name:en?'Cancel':'إلغاء',exact:true}).click();await field.waitFor({state:'hidden'});await capture('address-cancelled');
 R.cases.push({id:'address-cancel',role:'customer',steps:['Cancel invalid blank form'],expected:'Editor closes without saving',actual:'Editor closed; no successful save reported',status:'pass',screenshot:'screenshots/address-cancelled.png'});

 R.stage='address-save';
 const sample='QA Address 031';
 if(await add.count()===0){await scrollFind(addresses);await addresses.first().click();}
 await scrollFind(add);await add.first().click();
 const form=page.getByRole('alertdialog');await form.waitFor();
 const fieldsInForm=form.getByRole('textbox');await fieldsInForm.nth(4).waitFor();
 await enter(fieldsInForm.nth(4),'US');
 await enter(fieldsInForm.nth(0),sample);
 await enter(fieldsInForm.nth(1),'+12025550123');
 await enter(fieldsInForm.nth(2),'Test City');
 await enter(fieldsInForm.nth(3),'031 Synthetic Street');
 await save.click();
 const review=page.getByRole('button',{name:en?'Return to review':'العودة للمراجعة',exact:true});
 const outcome=await Promise.race([form.waitFor({state:'hidden',timeout:13000}).then(()=> 'closed'),review.waitFor({timeout:13000}).then(()=> 'unverified')]);
 if(outcome==='unverified'){
  const aria=await form.ariaSnapshot();
  await check('post_submit_retains_input_and_blocks_resubmit',aria.includes(sample)&&aria.includes('031 Synthetic Street')&&await save.isDisabled()&&(en?aria.includes('Save completion is unverified.'):aria.includes('لم يثبت اكتمال الحفظ')));
  await capture('address-save-unverified');
  R.cases.push({id:'address-post-submit-failure',role:'customer',steps:['Submit valid synthetic address','Observe review state'],expected:'On unverified completion retain input and disable resubmit',actual:'Generic warning, retained fields, disabled Save',status:'pass',screenshot:'screenshots/address-save-unverified.png'});
  await review.click();const discard=page.getByRole('button',{name:en?'Leave':'مغادرة',exact:true}); await discard.click({timeout:5000});await form.waitFor({state:'hidden',timeout:8000});
 }
 const hasAddress=async()=>{for(let i=0;i<8;i++){const a=await page.locator('body').ariaSnapshot();if(a.includes(sample)&&a.includes('031 Synthetic Street'))return true;await page.mouse.move(Math.min(310,Number(process.env.QA_WIDTH)-25),700);await page.mouse.wheel(0,420);await page.waitForTimeout(200);}return false;};
 const visible=await hasAddress();R.address_save={outcome,visible_before_relogin:visible};await capture('address-saved');
 R.cases.push({id:'address-save',role:'customer',steps:['Open add address','Enter a valid synthetic address','Save'],expected:'Editor closes and synthetic row is visible',actual:visible?'Synthetic row and address line visible':'Synthetic address not visible; save not verified',status:visible&&outcome==='closed'?'pass':'blocked',screenshot:'screenshots/address-saved.png'});
 R.stage='address-relogin';
 await logoutLocalized();await page.reload({waitUntil:'domcontentloaded'});if(en){const locale=page.getByRole('button',{name:'English',exact:true});try{await locale.click({timeout:8000});}catch{}}await fields();
 await enter(page.getByRole('textbox',{name:contact,exact:true}),customer.contact);
 await enter(page.getByRole('textbox',{name:en?'Password':'كلمة المرور',exact:true}),customer.password);
 await page.getByRole('button',{name:sign,exact:true}).click();await page.waitForURL(/catalog|account/);
 await nav('/account');await scrollFind(addresses);await addresses.first().click();
 let persisted=await hasAddress();if(!persisted&&outcome==='closed'&&process.env.SELECT_COMPANY==='1'){await selectCompany();await nav('/account');await scrollFind(addresses);await addresses.first().click();persisted=await hasAddress();R.address_save.reselected_after_relogin=true;}R.address_save.visible_after_relogin=persisted;await capture('address-after-relogin');
 R.cases.push({id:'address-relogin',role:'customer',steps:['Sign out','Reload browser','Sign in with same account','Open delivery addresses'],expected:'Synthetic address remains visible after reload and sign in',actual:persisted?'Synthetic row and address line visible':'Synthetic address not found after reload and sign-in',status:persisted?'pass':'blocked',screenshot:'screenshots/address-after-relogin.png'});
 await check('no_external_requests',R.blocked.length===0);await check('no_missing_assets',R.missing.length===0);await check('no_page_errors',R.errors.length===0);R.ok=true;R.stage='done';
}catch(error){R.error=String(error);try{await capture('failure');}catch{}process.exitCode=1;}
finally{fs.writeFileSync(out+'/acceptance.json',JSON.stringify(R,null,2));await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
