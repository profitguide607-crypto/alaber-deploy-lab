// Offline UI acceptance: a fresh ephemeral browser, no API business fixtures.
// Requires WEB_ROOT and CLOSURE_EVIDENCE_DIR; never contacts a real backend.
const fs=require('fs'),path=require('path'),crypto=require('crypto');
const {chromium}=require(process.env.PLAYWRIGHT_MODULE || 'playwright');
if(!process.env.WEB_ROOT || !process.env.CLOSURE_EVIDENCE_DIR) throw Error('WEB_ROOT and CLOSURE_EVIDENCE_DIR required');
const root=path.resolve(process.env.WEB_ROOT),out=path.resolve(process.env.CLOSURE_EVIDENCE_DIR);
fs.mkdirSync(path.join(out,'screenshots'),{recursive:true});
const ORIGIN='https://login.acceptance.test';
const NEW='Public-offline-fixture-round007-Aa123';
const R={stage:'boot',checks:{},detail:{},errors:[],blocked:[],missing:[],
 artifact:{source_commit:process.env.BUNDLE_SOURCE_COMMIT || null,
 main_js_sha256:crypto.createHash('sha256').update(fs.readFileSync(path.join(root,'main.dart.js'))).digest('hex')},
 limits:{offline_only:true,business_transactions_created:false,physical_android:false,new_web_build:false}};
function save(){fs.writeFileSync(out+'/dock-acceptance.json',JSON.stringify(R,null,2));}
(async()=>{
 const browser=await chromium.launch({headless:true,args:['--no-sandbox','--enable-unsafe-swiftshader']});
 const ctx=await browser.newContext({viewport:{width:390,height:1000},serviceWorkers:'block',hasTouch:true});
 const page=await ctx.newPage();
 page.on('pageerror',e=>R.errors.push(e.message));
 const types={'.html':'text/html','.js':'application/javascript','.json':'application/json','.wasm':'application/wasm','.png':'image/png','.ttf':'font/ttf','.otf':'font/otf'};
 await page.route('**/*',async r=>{const u=new URL(r.request().url());let rel;
  if(u.origin===ORIGIN)rel=decodeURIComponent(u.pathname).replace(/^\/+/,'')||'index.html';
  else if(u.hostname==='www.gstatic.com'&&u.pathname.includes('/flutter-canvaskit/'))rel='canvaskit/'+u.pathname.split('/').pop();
  else {R.blocked.push(u.origin+u.pathname);return r.abort();}
  const p=path.resolve(root,rel);
  if(!p.startsWith(root+'/')||!fs.existsSync(p)){R.missing.push(rel);return r.fulfill({status:404,body:'nf'});}
  return r.fulfill({contentType:types[path.extname(p)]||'application/octet-stream',body:fs.readFileSync(p)});});
 const cdp=await ctx.newCDPSession(page);
 async function enter(loc,v){await loc.click();await page.waitForTimeout(120);await loc.fill(v);await page.waitForTimeout(200);if(await loc.inputValue()!==v)throw Error('entry lost');}
 async function shot(n){await page.screenshot({path:`${out}/screenshots/${n}.png`});}
 async function aria(n){fs.writeFileSync(`${out}/${n}-aria.txt`,await page.locator('body').ariaSnapshot());}
 async function dock(){for(const lab of ['مساعدك الذكي','مساعد المتجر','المساعد الذكي']){
   const l=page.locator(`flt-semantics[aria-label="${lab}"]`);const c=await l.count();R.detail['count_'+lab]=c;
   for(let i=0;i<c;i++){const b=await l.nth(i).boundingBox();if(b&&b.y>150)return{l:l.nth(i),b};}}
  const any=page.locator('flt-semantics[aria-label*="مساعد"]');const n=await any.count();R.detail.any_assistant_nodes=n;return null;}
 async function touchDrag(b,dx,dy){const cx=b.x+b.width/2,cy=b.y+b.height/2;
  await cdp.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[{x:cx,y:cy}]});
  for(let i=1;i<=18;i++){await cdp.send('Input.dispatchTouchEvent',{type:'touchMove',touchPoints:[{x:cx+dx*i/18,y:cy+dy*i/18}]});await page.waitForTimeout(18);}
  await cdp.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[]});}
 try{
  R.stage='login';
  await page.goto(ORIGIN+'/#/sign-in',{waitUntil:'domcontentloaded'});
  await page.getByRole('textbox',{name:'الهاتف أو البريد',exact:true}).waitFor({timeout:60000});
  const rem=page.getByRole('checkbox'); if(await rem.getAttribute('aria-checked')==='true'){await rem.click();await page.waitForTimeout(200);}
  if(await rem.getAttribute('aria-checked')!=='false')throw Error('Temporary login precondition failed');
  await enter(page.getByRole('textbox',{name:'الهاتف أو البريد',exact:true}),'admin');
  await enter(page.getByRole('textbox',{name:'كلمة المرور',exact:true}),'123456789Aa');
  await page.getByRole('button',{name:'تسجيل الدخول',exact:true}).click();
  await page.waitForURL(/#\/(change-password|catalog)/,{timeout:60000});await page.waitForTimeout(1000);R.detail.after_login=page.url();
  if(page.url().includes('change-password')){
    const b=page.getByRole('textbox');const n=await b.count();
    if(n===3){await enter(b.nth(0),'123456789Aa');await enter(b.nth(1),NEW);await enter(b.nth(2),NEW);}
    else{await enter(b.nth(0),NEW);await enter(b.nth(1),NEW);}
    await page.getByRole('button').filter({hasText:/حفظ|تغيير|تأكيد/}).last().click();
    await page.waitForURL(/#\/catalog/,{timeout:60000});R.checks.password_changed=true;
  }
  R.detail.after_change=page.url();
  R.stage='enable';
  await page.evaluate(()=>location.hash='/admin/connect');await page.getByRole('switch').first().waitFor({timeout:30000});
  R.detail.connect_url=page.url(); await aria('owner-connect'); await shot('01-owner-connect');
  const sw=page.getByRole('switch');const sc=await sw.count();R.detail.switch_count=sc;
  for(let i=0;i<Math.min(sc,2);i++){const on=await sw.nth(i).getAttribute('aria-checked');if(on!=='true'){await sw.nth(i).click();await page.waitForTimeout(300);}}
  await page.getByRole('button',{name:/حفظ إعدادات المساعد المحلي/}).click();
  await page.waitForTimeout(2500);
  await aria('owner-connect-after-save'); await shot('01b-owner-connect-saved');
  R.detail.save_message=(await page.locator('body').innerText()).match(/حُفظت[^\n]*|لم يُعتمد[^\n]*/);
  // Temporary login must remain within this running session: no reload.
  R.detail.no_reload=true;

  // The floating dock is intentionally NOT drawn on HomeScreen (/catalog); it is drawn on
  // product/cart/orders/account. Accept on /cart, then verify persistence on /account.
  R.detail.before_cart_url=page.url();
  R.stage='dock-cart';
  await page.evaluate(()=>location.hash='/cart');await page.waitForTimeout(6000);
  R.detail.cart_url=page.url();await aria('dock-cart');await shot('02-cart');
  let d=await dock();
  if(!d){R.checks.dock_visible=false;process.exitCode=1;save();await browser.close();return;}
  R.checks.dock_visible=true;
  const start=await d.l.nth(0).boundingBox();R.detail.box_initial=start;
  await shot('03-dock-visible');
  R.stage='drag';
  await touchDrag(start,-60,-120);await page.waitForTimeout(1500);await shot('04-dock-dragged');
  const after=await dock();const b1=after?await after.l.nth(0).boundingBox():null;R.detail.box_after_drag=b1;
  R.checks.diagonal_drag_moves=!!b1&&Math.abs(b1.x-start.x)>8&&Math.abs(b1.y-start.y)>8;
  R.stage='persist';
  await page.evaluate(()=>location.hash='/account');await page.waitForTimeout(6000);
  await aria('dock-account');await shot('05-account');
  const d2=await dock();const b2=d2?await d2.l.nth(0).boundingBox():null;R.detail.box_after_nav=b2;
  R.checks.position_persists_in_session=!!b2&&!!b1&&Math.abs(b2.x-b1.x)<3&&Math.abs(b2.y-b1.y)<3;
  R.stage='uncover-target';
  const target=page.getByRole('button',{name:'إدارة الطلبات',exact:true});
  await target.waitFor();
  const tb=await target.boundingBox();
  function intersection(a,b){return Math.max(0,Math.min(a.x+a.width,b.x+b.width)-Math.max(a.x,b.x))*Math.max(0,Math.min(a.y+a.height,b.y+b.height)-Math.max(a.y,b.y));}
  R.detail.target_before=tb;
  R.checks.target_initially_overlapped=intersection(tb,b2)>0;
  if(!R.checks.target_initially_overlapped)throw Error('Precondition failed: target is not under dock');
  await touchDrag(b2,-150,-170);await page.waitForTimeout(1200);
  const moved=await dock();const clear=await moved.l.nth(0).boundingBox();
  const targetAfter=await target.boundingBox();
  R.detail.box_after_uncover=clear;R.detail.target_after=targetAfter;
  R.detail.intersection_area_after=intersection(clear,targetAfter);
  R.checks.target_not_intersecting_dock=R.detail.intersection_area_after===0;
  if(!R.checks.target_not_intersecting_dock)throw Error('Dock still overlaps target');
  await shot('06-target-uncovered');
  await target.click();
  // This destination is pushed via Navigator: hash may remain /account.
  await page.getByRole('heading',{name:'إدارة الطلبات',exact:true}).waitFor({timeout:30000});
  R.checks.uncovered_button_click_navigates=true;
  R.detail.target_result_url=page.url();R.detail.target_result_heading='إدارة الطلبات';
  await aria('target-result');await shot('07-target-clicked');
  R.stage='temporary-session-reload';
  await page.reload({waitUntil:'domcontentloaded'});
  await page.getByRole('textbox',{name:'الهاتف أو البريد',exact:true}).waitFor({timeout:60000});
  R.checks.temporary_session_not_restored=true;
  R.detail.after_reload_url=page.url();
  R.detail.assistant_nodes_after_reload=await page.locator('flt-semantics[aria-label*="مساعد"]').count();
  R.checks.no_assistant_without_session=R.detail.assistant_nodes_after_reload===0;
  await aria('after-reload');
  R.checks.no_page_errors=R.errors.length===0;
  R.checks.no_missing_assets=R.missing.length===0;
  R.stage='done';R.checks.ok=Object.values(R.checks).every(Boolean);
 }catch(e){R.error=String(e).slice(0,600);R.detail.failure_url=page.url();await aria('failure');await shot('failure');process.exitCode=1;}
 save();if(!R.checks.ok)process.exitCode=1;await browser.close();
})().catch(e=>{R.error=String(e).slice(0,600);save();process.exit(1);});
