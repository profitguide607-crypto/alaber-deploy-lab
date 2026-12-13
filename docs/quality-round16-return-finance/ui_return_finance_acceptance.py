from ui_common import UI
import ui_common
from pathlib import Path
import json,re,sys
O=Path('/home/user/round16-return-finance-acceptance');(O/'ui').mkdir(parents=True,exist_ok=True);ui_common.O=O
mode=sys.argv[1] if len(sys.argv)>1 else 'probe'
invoice='PI-1793720823333000' if mode in ['probe','paid'] else 'PI-1793723974371000'
with UI() as u:
 u.g.wait_for_timeout(18000)
 u.open('/#/admin/purchasing/returns/'+invoice)
 u.g.wait_for_timeout(3000)
 u.g.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
 u.g.wait_for_timeout(300)
 u.snap(mode+'-initial',{'invoice_id':invoice,'accounting_acceptance':False})
 if mode=='probe':sys.exit(0)
 u.fill('الكمية','1')
 u.pick('^حساب استلام الاسترداد الفعلي',steps=0)
 u.fill('مرجع الاسترداد الفعلي المرتبط','R16-LINKED-REFUND-'+mode.upper()+'-01')
 u.fill('سعر صرف الاسترداد المعتمد','12' if mode=='paid' else '16')
 data=u.snap(mode+'-preview',{'invoice_id':invoice})
 b=u.g.get_by_role('button',name='ترحيل المردود',exact=True)
 assert b.count()==1 and b.is_enabled(),'Refund preview rejected; never force acceptance'
 u.save_once(mode+'-return','ترحيل المردود')
 result=u.snap(mode+'-result',{'invoice_id':invoice,'approval_clicked_once':True,'accounting_acceptance':False})
 assert 'تم الترحيل PR-' in result['text'],'Inspect rollback or error before retrying'
