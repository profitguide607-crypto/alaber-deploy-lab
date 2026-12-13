import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createRequire} from 'node:module';
const require=createRequire(new URL('../server/package.json',import.meta.url));
const ts=require('typescript');
const path=new URL('../server/src/catalog/storefront-settings.ts',import.meta.url);
const compiled=ts.transpileModule(readFileSync(path,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
const module={exports:{}};
new Function('require','module','exports',compiled)(require,module,module.exports);
const parse=module.exports.parseStorefrontSettings;
// Pure validation only. Never starts a server or opens any database.
const card={id:'a',title:'عنوان',categoryId:'real-id'};
test('public settings roundtrip has presentation only',()=>{const s=parse({cards:[card]});assert.deepEqual(parse(s),s);assert.equal(s.cards[0].categoryId,'real-id');});
for(const [name,value]of Object.entries({array:[],unknown:{password:'x'},title:{title:9},color:{primary:'#fff'},motion:{motion:1},duplicate:{cards:[card,card]},emptyTitle:{cards:[{...card,title:''}]},badID:{cards:[{...card,id:'x/y'}]},query:{loginImages:['https://example.org/a.png?token=x']},http:{loginImages:['http://example.org/a.png']},credentials:{loginImages:['https://a:b@example.org/a.png']},base64:{loginImages:['data:image/png;base64,eA==']},tooMany:{cards:Array.from({length:13},(_,i)=>({...card,id:`a${i}`}))}})){
 test(`pure server validator rejects ${name}`,()=>assert.throws(()=>parse(value)));
}
test('controller is company-bound public projection and guarded write with revision CAS',()=>{
 const s=readFileSync(new URL('../server/src/catalog/storefront.controller.ts',import.meta.url),'utf8');
 assert.match(s,/@Controller\('catalog\/companies\/:companyId\/storefront'\)/);assert.match(s,/@UseGuards\(AccessTokenGuard\)/);
 assert.match(s,/companies:manage/);assert.match(s,/old.revision!==body.expectedRevision/);assert.match(s,/BEGIN IMMEDIATE/);
 assert.match(s,/ROLLBACK/);assert.doesNotMatch(s,/company_products|journal_entries|payment_receipts|inventory_balances/);
});
test('local presentation descriptor cannot generic-sync or replay',()=>{
 const s=readFileSync(new URL('../app/lib/core/database/local_entity_registry.dart',import.meta.url),'utf8');
 assert.match(s,/LocalEntityDescriptor\(\s*'company_storefront',\s*notes:/);
});
test('new migration is additive and does not alter legacy tables or permissions',()=>{
 const s=readFileSync(new URL('../server/src/migrations/069_company_storefront.ts',import.meta.url),'utf8');
 assert.match(s,/CREATE TABLE company_storefront_settings/);assert.doesNotMatch(s,/\b(?:ALTER|DELETE|UPDATE)\b|INSERT INTO roles|INSERT INTO permissions/i);
});
test('header never reads runtime or shows a sync lamp',()=>{
 const s=readFileSync(new URL('../app/lib/core/widgets/header_tools.dart',import.meta.url),'utf8');
 const widget=s.slice(s.indexOf('class HeaderTools'));
 assert.doesNotMatch(widget,/ref\.(?:watch|read)\(syncRuntimeProvider|SyncLampState|DecoratedBox/);assert.match(widget,/ConnectHeaderButton/);assert.match(widget,/Icons\.search/);
});
