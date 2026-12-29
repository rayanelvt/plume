# Les réglages avancés que le moteur dessine lui-même prennent l'allure de l'app : gris doux, coins ronds, une seule couleur d'accent.
# allure.py <share/theme_definitions/ios>
import re,sys,os,glob
D=sys.argv[1]; A,B,F="#4a6cf7","#d9d9de","#f5f5f7"
def svg(n,vue,corps): open(f"{D}/{n}.svg","w").write(f'<svg version="1.1" viewBox="{vue}" xmlns="http://www.w3.org/2000/svg">\n{corps}\n</svg>\n')
def carre(fond,bord,r=7,l=1): return f' <rect x=".5" y=".5" width="43" height="25" rx="{r}" ry="{r}" fill="{fond}" stroke="{bord}" stroke-width="{l}"/>'
for f in glob.glob(D+"/*.svg"): # d'abord tout le bleu et le gris d'origine
    s=open(f).read(); s=re.sub("#007aff|#0273f8|#0071f0",A,s,flags=re.I).replace("#79b9ff","#b9c6fb").replace("#8e8e93","#c9c9ce"); open(f,"w").write(s)
for n in ("common-rect","combobox"): svg(n,"0 0 44 26",carre("#ffffff",B))
for n in ("common-rect-disabled","combobox-disabled"): svg(n,"0 0 44 26",carre("#fafafb","#ececef"))
svg("pushbutton-default","0 0 44 26",carre(F,"#e4e4e8")); svg("pushbutton-disabled","0 0 44 26",carre("#fafafb","#f0f0f2")); svg("pushbutton-rollover","0 0 44 26",carre(A,A))
for n,c in (("combobox-button","#8a8a90"),("combobox-button-disabled","#cfcfd4")): svg(n,"0 0 35 36",f' <path d="m12.6 16 4.9 5 4.9-5" fill="none" stroke="{c}" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>')
gauche="m7.5 .5h36v25h-36c-3.9 0-7-3.1-7-7v-11c0-3.9 3.1-7 7-7z"; droite="m.5 .5h36c3.9 0 7 3.1 7 7v11c0 3.9-3.1 7-7 7h-36z"
moins='<rect x="16.5" y="12.2" width="11" height="1.6" rx=".8" fill="{0}"/>'; plus=moins+'<rect x="21.2" y="7.5" width="1.6" height="11" rx=".8" fill="{0}"/>'
for etat,fond,trait in (("",F,"#3a3a3c"),("-pressed","#e2e2e7","#3a3a3c"),("-disabled","#fafafb","#cfcfd4")):
    svg("spinbox-left"+etat,"0 0 44 26",f' <path d="{gauche}" fill="{fond}" stroke="#e4e4e8"/>\n '+moins.format(trait)); svg("spinbox-right"+etat,"0 0 44 26",f' <path d="{droite}" fill="{fond}" stroke="#e4e4e8"/>\n '+plus.format(trait))
for n,f in (("first",gauche),("middle","m.5 .5h43v25h-43z"),("last",droite)):
    svg("tabitem-"+n,"0 0 44 26",f' <path d="{f}" fill="{F}" stroke="{F}"/>'); svg(f"tabitem-{n}-selected","0 0 44 26",f' <path d="{f}" fill="#e3e8fd" stroke="#e3e8fd"/>')
for etat,k in (("","#c4c4ca"),("-pressed","#a9a9b0"),("-disabled","#e4e4e8")): svg("tick-off"+etat,"0 0 26 26",f' <circle cx="13" cy="13" r="11.6" fill="#ffffff" stroke="{k}" stroke-width="1.6"/>')
for etat,k in (("",A),("-pressed","#3b59d6"),("-disabled","#c9c9ce")): svg("tick-on"+etat,"0 0 26 26",f' <circle cx="13" cy="13" r="12.4" fill="{k}"/>\n <path d="m7.6 13.4 3.7 3.7 7.2-7.6" fill="none" stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>')
p=D+"/definition.xml"; s=open(p).read()
s=re.sub("#007AFF",A,s,flags=re.I)
def reg(n,v):
    global s
    s,k=re.subn(rf'(<{n} value=")[^"]*"',rf'\g<1>{v}"',s); assert k==1,(n,k)
for n in ("buttonTextColor","defaultActionButtonTextColor","actionButtonTextColor","actionButtonRolloverTextColor"): reg(n,"#1d1d1f")
for n in ("highlightColor","menuHighlightColor","activeColor","menuBarRolloverColor"): reg(n,"#E3E8FD")
for n in ("highlightTextColor","menuHighlightTextColor","activeTextColor","tabHighlightTextColor"): reg(n,"#1D1D1F")
for n in ("tabTextColor","tabRolloverTextColor"): reg(n,"#6E6E73")
reg("disableColor","#B4B4BA"); reg("menuBorderColor","#E4E4E8"); reg("shadowColor","#D9D9DE"); reg("darkShadowColor","#C4C4CA"); reg("checkedColor","#E9E9EE")
# les traits de séparation : fins et gris
s,k=re.subn(rf'<line stroke="{A}" fill="{A}" stroke-width="2"','<line stroke="#E8E8EC" fill="#E8E8EC" stroke-width="1"',s); assert k==4,k
s=s.replace('stroke="#8e8e93" stroke-width="6"','stroke="#E4E4E8" stroke-width="4"').replace(f'stroke="{A}" stroke-width="6"',f'stroke="{A}" stroke-width="4"')
open(p,"w").write(s); print("Fenêtres avancées : dessins refaits")
