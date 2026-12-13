// Read-only SQL preparation against an explicitly supplied isolated schema.
// Never instantiate a service, execute a report, generate business rows or migrate.
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
if(process.argv.length!==3)throw new Error('Supply an isolated acceptance SQLite file path');
const file=process.argv[2];
const digest=()=>createHash('sha256').update(readFileSync(file)).digest('hex');
const before=digest();
const source=readFileSync(fileURLToPath(new URL('../server/src/accounting/sales-tax-report.service.ts',import.meta.url)),'utf8');
const db=new DatabaseSync(file,{readOnly:true});
const checks=[];
try{
  const expressions=[...source.matchAll(/this\.db\.prepare\(\s*(`[^`]*`|'(?:\\.|[^'\\])*')\s*\)/g)];
  if(expressions.length<6)throw new Error('Not all expected static report queries were found');
  for(const [index,match] of expressions.entries()){
    const sql=match[1].slice(1,-1).replaceAll("\\'","'");
    if(!/^\s*SELECT\b/i.test(sql)||sql.includes('${'))throw new Error('Only static SELECT preparation is allowed');
    db.prepare(sql); // Compiles SQL only. Does not step, read rows, or change data.
    checks.push({query:index+1,prepared:true});
  }
}finally{db.close();}
const after=digest();
const result={schema_read_only:true,query_preparation_only:true,queries:checks,
  source_sha256:createHash('sha256').update(source).digest('hex'),
  isolated_database_main_file_unchanged:before===after,
  business_rows_read:false,business_rows_created:false,report_executed:false,
  migration_executed:false,historical_upgrade_accepted:false,financial_report_accepted:false,
  passed:checks.length>=6&&before===after};
console.log(JSON.stringify(result,null,2));
process.exitCode=result.passed?0:1;
