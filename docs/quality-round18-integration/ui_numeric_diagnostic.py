from ui_common import UI
with UI() as u:
 u.open('/admin/banks');u.click('إضافة حساب بنكي')
 f=u.g.get_by_role('textbox',name='آخر أربعة أرقام',exact=True);f.click();u.g.keyboard.type('1234',delay=100);u.g.wait_for_timeout(500)
 print('BOXES',u.g.get_by_role('textbox').evaluate_all('(nodes)=>nodes.map(n=>({label:n.getAttribute("aria-label"),value:n.value,type:n.type}))'))
 u.snap('numeric-keypress-diagnostic')
