from pathlib import Path
import json,hashlib
R=Path('/home/user/proj/extracted/Alaber-A26.20.206-main');D=R/'docs/quality-round17-closure-progress';O=Path('/home/user/round18')
def load(n):return json.loads((D/n).read_text())
rec=load('reconciliation.json');backup=load('backup-integrity.json');continuity=json.loads((R/'docs/quality-round18/continuity.json').read_text())
retained=[]
for item in continuity['previous_evidence_retained']:
 actual=hashlib.sha256((R/item['path']).read_bytes()).hexdigest();retained.append({'path':item['path'],'unchanged':actual==item['sha256']})
accounts=rec['accounts'];amount=sum(accounts[code]['creditMinor']-accounts[code]['debitMinor'] for code in ['5320','5220','5210','5341','5342','5343'])
# This is a read-only calculation from real retained UI evidence, not a server
# runtime test and not a fabricated transaction/ledger balancing operation.
assets=sum(accounts[code]['debitMinor']-accounts[code]['creditMinor'] for code in ['1160','1110','1310'])
capital=accounts['3100']['creditMinor']-accounts['3100']['debitMinor'];liability=accounts['2110']['creditMinor']-accounts['2110']['debitMinor']
f=Path('/home/user/round17-closure/workspace-R17.alabersqlite');digest=hashlib.sha256(f.read_bytes()).hexdigest()
result={'kind':'read_only_reconciliation_of_R17_UI_evidence_not_new_server_acceptance','baseline_journal_count':rec['journal_count'],'debit_minor':rec['total_debit'],'credit_minor':rec['total_credit'],'net_income_minor':amount,'recorded_net_income_minor':rec['period_income'],'assets_minor':assets,'capital_plus_income_plus_liabilities_minor':capital+amount+liability,'corrected_formula_matches_retained_UI':amount==rec['period_income'] and assets==capital+amount+liability,'retained_evidence':retained,'R17_backup_file_sha256':digest,'backup_matches_previously_restored_file':digest==backup['encrypted_file_sha256'],'backup_restore_repeated':False,'new_business_documents_created':0,'historical_records_written':False,'all_passed':all(x['unchanged'] for x in retained) and digest==backup['encrypted_file_sha256'] and assets==capital+amount+liability and amount==rec['period_income']}
(O/'retained-evidence-verification.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print(json.dumps(result,ensure_ascii=False,indent=2));assert result['all_passed']
