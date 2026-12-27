# Fabrique les modèles : soffice --headless --accept='socket,host=127.0.0.1,port=2002;urp;' puis python3 fabrique.py (écrit dans ./gab).
import uno
from com.sun.star.beans import PropertyValue
c=uno.getComponentContext(); r=c.ServiceManager.createInstanceWithContext("com.sun.star.bridge.UnoUrlResolver",c)
x=r.resolve("uno:socket,host=127.0.0.1,port=2002;urp;StarOffice.ComponentContext"); d=x.ServiceManager.createInstanceWithContext("com.sun.star.frame.Desktop",x)
def pv(**k): return tuple(PropertyValue(a,0,b,0) for a,b in k.items())
def neuf(q): return d.loadComponentFromURL(q if ":" in q else "private:factory/"+q,"_blank",0,pv(Hidden=True))
def garde(doc,f,filtre): doc.storeToURL("file://"+f,pv(FilterName=filtre))

import os,json,sys
from com.sun.star.awt import Size,Point
from com.sun.star.awt.FontSlant import ITALIC
from com.sun.star.table import BorderLine2
from com.sun.star.style.ParagraphAdjust import CENTER,RIGHT,LEFT
from com.sun.star.style import LineSpacing
from com.sun.star.drawing.FillStyle import SOLID,NONE as VIDE
from com.sun.star.drawing.LineStyle import NONE as SANS
from com.sun.star.text.TextContentAnchorType import AS_CHARACTER
from com.sun.star.text.ControlCharacter import PARAGRAPH_BREAK
O=os.getcwd()+"/gab"
def mets(p,**k):
    for a,b in k.items():
        try: setattr(p,a,b)
        except Exception as x: print("  ?",a,type(x).__name__,str(x)[:60])
def trait(c,l=18):
    b=BorderLine2(); b.Color=c; b.OuterLineWidth=l; b.LineWidth=l; return b
P={"epure":(0x2C2C2E,0x1D1D1F,0x0A6CD6,0xF3F6FA,0xD8E2EE,0x6E6E73),"sauge":(0x2C332E,0x2F4A3A,0x3E8E5A,0xEDF5EF,0xCFE0D4,0x6B7F71),"edito":(0x262626,0x111111,0x9A3B2E,0xFAF6F1,0xE3D8CA,0x7A6F63),"lavande":(0x33303D,0x4A3F73,0x7A5FC0,0xF5F2FC,0xDDD5F0,0x7D7690),
 "terre":(0x3A2E29,0x6B3A2A,0xC0603F,0xFCF3EE,0xEBD3C7,0x8C7468),"ocean":(0x24333B,0x0F4C5C,0x14808F,0xEEF8F9,0xC5E2E6,0x5E7A83),"poudre":(0x3B3034,0x8A3F5A,0xC4617F,0xFDF3F6,0xF1D3DC,0x8F7780),"nuit":(0x23283B,0x1B2550,0x4F58BE,0xF1F2FC,0xCFD3F2,0x686E8C),"miel":(0x352D1F,0x6B4A10,0xB07A12,0xFDF7E8,0xEFDFB6,0x8A7A55)}
class W:
    def __init__(s,pal,titres="Avenir Next",corps="Avenir Next",taille=10.5,marge=2200,centre=False):
        s.d=neuf("swriter"); s.k=P[pal]; s.t=s.d.Text; s.c=s.t.createTextCursor(); s.debut=True
        f=s.d.StyleFamilies.getByName("ParagraphStyles"); e,t,a,cl,do,se=s.k
        L=LineSpacing(); L.Mode=0; L.Height=125
        mets(f.getByName("Standard"),CharFontName=corps,CharHeight=taille,CharColor=e,ParaLineSpacing=L)
        mets(f.getByName("Text body"),CharFontName=corps,CharHeight=taille,CharColor=e,ParaLineSpacing=L,ParaBottomMargin=200,ParaTopMargin=0)
        aj=CENTER if centre else LEFT
        mets(f.getByName("Title"),CharFontName=titres,CharHeight=30.0,CharWeight=150.0,CharColor=t,ParaAdjust=aj,ParaTopMargin=0,ParaBottomMargin=100)
        mets(f.getByName("Subtitle"),CharFontName=titres,CharHeight=13.0,CharColor=se,ParaAdjust=aj,ParaTopMargin=0,ParaBottomMargin=500)
        for n,h,c,av,ap in(("Heading 1",16.0,a,550,150),("Heading 2",12.5,t,350,100),("Heading 3",11.0,a,250,60)): mets(f.getByName(n),CharFontName=titres,CharHeight=h,CharWeight=150.0,CharColor=c,ParaTopMargin=av,ParaBottomMargin=ap,CharPosture=uno.Enum("com.sun.star.awt.FontSlant","NONE"))
        mets(f.getByName("Quotations"),CharFontName=corps,CharColor=se,CharPosture=ITALIC,ParaLeftMargin=600,ParaRightMargin=600,ParaBottomMargin=300)
        g=s.d.StyleFamilies.getByName("PageStyles").getByName("Standard"); mets(g,Width=21000,Height=29700,LeftMargin=marge,RightMargin=marge,TopMargin=2000,BottomMargin=1800); s.large=21000-2*marge; s.g=g
    def p(s,txt,st="Text body",**k):
        if not s.debut: s.t.insertControlCharacter(s.c,PARAGRAPH_BREAK,False)
        s.debut=False; s.c.ParaStyleName=st; mets(s.c,NumberingStyleName="")
        for a in("CharColor","CharWeight","CharHeight","ParaAdjust","ParaTopMargin","ParaBottomMargin","BottomBorder","ParaBackColor","CharFontName"):
            try: s.c.setPropertyToDefault(a)
            except Exception: pass
        n=s.t.createTextCursorByRange(s.c); s.t.insertString(s.c,txt,False)
        mets(s.c,**k); return s
    def liste(s,l,num=False):
        for i in l:
            s.p(i,"Text body",ParaBottomMargin=80)
            s.c.NumberingStyleName="Numbering 123" if num else "List 1"
        return s
    def table(s,l,larg=None,tete=True,zebre=True,lignes=True,droite=(),aeree=120,**k):
        s.p("","Standard",ParaTopMargin=0,ParaBottomMargin=0,CharHeight=4.0)
        t=s.d.createInstance("com.sun.star.text.TextTable"); n=len(l[0]); t.initialize(len(l),n); s.t.insertTextContent(s.c,t,False)
        e,ti,a,cl,do,se=s.k; z=trait(do); v=BorderLine2(); b=t.TableBorder2
        b.TopLine=b.BottomLine=b.HorizontalLine=z if lignes else v; b.LeftLine=b.RightLine=b.VerticalLine=v
        for x in("Top","Bottom","Horizontal","Left","Right","Vertical"): setattr(b,"Is"+x+"LineValid",True)
        t.TableBorder2=b
        if larg:
            q=t.TableColumnSeparators; S=t.TableColumnRelativeSum; som=sum(larg); ac=0
            for i in range(n-1): ac+=larg[i]; q[i].Position=int(S*ac/som)
            t.TableColumnSeparators=q
        for y,r in enumerate(l):
            for x,m in enumerate(r):
                c=t.getCellByPosition(x,y); u=c.createTextCursor(); c.setString(m); u=c.createTextCursor(); u.gotoStart(False); u.gotoEnd(True); u.ParaStyleName="Table Contents"
                mets(c,TopBorderDistance=aeree,BottomBorderDistance=aeree,LeftBorderDistance=150,RightBorderDistance=150)
                if x in droite: u.ParaAdjust=RIGHT
                if tete and y==0: c.BackColor=a; u.CharColor=0xFFFFFF; u.CharWeight=150.0
                elif zebre and y%2==0: c.BackColor=cl
        s.tb=t; s.c.gotoEnd(False); return s
    def fin(s,n,titre,fam): fini(s.d,n,titre,fam,"ott","writer8_template","writer_pdf_Export")
L=[]
def fini(d,n,titre,fam,ext,filtre,pdf):
    d.storeToURL("file://%s/%s.%s"%(O,n,ext),pv(FilterName=filtre)); d.storeToURL("file://%s/%s.pdf"%(O,n),pv(FilterName=pdf)); d.close(True); L.append(dict(id=n,titre=titre,famille=fam,fichier=n+"."+ext)); print(n)
R=RIGHT
def ecrits():
    # --- études
    w=W("sauge",corps="Georgia"); w.p("Titre du rapport","Title").p("Sous-titre · Votre nom · Date","Subtitle").p("Résumé","Heading 1").p("En quelques lignes, dites de quoi parle ce rapport et ce qu'il faut en retenir.").p("Contexte","Heading 1").p("Présentez la situation de départ, la question posée et les limites du travail.").p("Une phrase importante à mettre en avant.","Quotations").p("Résultats","Heading 1").p("Ce que montrent les chiffres","Heading 2").p("Commentez le tableau en une ou deux phrases.")
    w.table([["Élément","2025","2026","Évolution"],["Premier point","120","148","+ 23 %"],["Deuxième point","86","91","+ 6 %"],["Troisième point","54","49","− 9 %"]],(4,2,2,2),droite=(1,2,3)).p("Conclusion","Heading 1").p("Rappelez la réponse à la question de départ, puis la suite proposée.").fin("rapport","Rapport","Études")
    w=W("nuit"); w.p("Fiche de révision","Title").p("Matière · Chapitre · Date","Subtitle").p("L'essentiel","Heading 1").liste(["Première idée à retenir","Deuxième idée à retenir","Troisième idée à retenir"]).p("Définitions","Heading 1").table([["Notion","Définition"],["Mot-clé 1","Écrivez la définition avec vos propres mots."],["Mot-clé 2","Écrivez la définition avec vos propres mots."],["Mot-clé 3","Écrivez la définition avec vos propres mots."]],(1,3)).p("Exemple à connaître","Heading 1").p("Décrivez un exemple précis : date, lieu, personnes, conséquences.").p("Pièges à éviter","Heading 1").liste(["Une confusion fréquente","Une erreur classique"]).p("Je me teste","Heading 1").liste(["Question 1 ?","Question 2 ?","Question 3 ?"],True).fin("fiche","Fiche de révision","Études")
    w=W("edito","Baskerville","Baskerville",11.5,2500); w.p("Sujet de la dissertation","Title").p("Nom, classe, date","Subtitle").p("Introduction","Heading 1").p("Accroche. Définition des termes du sujet. Problématique. Annonce du plan.").p("I. Première partie","Heading 1").p("A. Premier argument","Heading 2").p("Idée, explication, exemple, lien avec le sujet.").p("B. Deuxième argument","Heading 2").p("Idée, explication, exemple, lien avec le sujet.").p("II. Deuxième partie","Heading 1").p("A. Premier argument","Heading 2").p("Idée, explication, exemple, lien avec le sujet.").p("B. Deuxième argument","Heading 2").p("Idée, explication, exemple, lien avec le sujet.").p("Conclusion","Heading 1").p("Bilan des deux parties, réponse claire à la problématique, ouverture.").fin("dissertation","Dissertation","Études")
    w=W("epure"); w.p("Cours du jour","Title").p("Matière · Date","Subtitle").table([["Questions et mots-clés","Notes"],["Quelle est l'idée principale ?","Prenez vos notes ici, par phrases courtes.\n\n\n\n"],["Quels exemples ?","\n\n\n\n"],["Ce que je n'ai pas compris","\n\n\n"]],(1,3),zebre=False).p("Résumé","Heading 1").p("Trois phrases, à écrire le soir même.").fin("notes","Prise de notes","Études")
    # --- travail
    w=W("ocean"); w.p("Prénom Nom","Title",ParaBottomMargin=0).p("Métier recherché","Subtitle",ParaBottomMargin=150).p("Ville · 06 00 00 00 00 · adresse@exemple.fr","Text body",CharColor=0x5E7A83).p("Profil","Heading 1").p("Deux phrases qui résument votre parcours et ce que vous cherchez.").p("Expérience","Heading 1").table([["2024 – 2026","Intitulé du poste, Entreprise\nCe que vous avez fait, avec un résultat chiffré si possible."],["2022 – 2024","Intitulé du poste, Entreprise\nCe que vous avez fait, avec un résultat chiffré si possible."]],(1,4),tete=False,zebre=False,lignes=False).p("Formation","Heading 1").table([["2022","Diplôme, École, Ville"],["2019","Diplôme, École, Ville"]],(1,4),tete=False,zebre=False,lignes=False).p("Compétences","Heading 1").table([["Logiciels","Traitement de texte, tableur, présentation"],["Langues","Français, anglais courant"],["Intérêts","Sport, musique, associations"]],(1,4),tete=False,zebre=False).fin("cv","CV moderne","Travail")
    w=W("edito","Didot","Georgia",10.5,2400,True); w.p("Prénom Nom","Title").p("Ville · 06 00 00 00 00 · adresse@exemple.fr","Subtitle").p("Expérience","Heading 1").p("Intitulé du poste","Heading 2").p("Entreprise, Ville. De 2024 à 2026. Décrivez vos missions et un résultat dont vous êtes fier.").p("Intitulé du poste","Heading 2").p("Entreprise, Ville. De 2022 à 2024. Décrivez vos missions.").p("Formation","Heading 1").p("Diplôme","Heading 2").p("École, Ville, 2022. Mention ou spécialité.").p("Compétences","Heading 1").liste(["Compétence professionnelle","Logiciel ou technique","Langue et niveau"]).fin("cv_classique","CV classique","Travail")
    w=W("epure","Helvetica Neue","Helvetica Neue",11,2500); w.p("Prénom Nom","Heading 2").p("Adresse\nCode postal, Ville\n06 00 00 00 00\nadresse@exemple.fr").p("Entreprise\nService des ressources humaines\nAdresse","Text body",ParaAdjust=R).p("À Ville, le 1er janvier 2026","Text body",ParaAdjust=R,ParaBottomMargin=500).p("Objet : candidature au poste de …","Text body",CharWeight=150.0,ParaBottomMargin=400).p("Madame, Monsieur,").p("Votre annonce a retenu mon attention parce que… Dites en deux phrases pourquoi cette entreprise et ce poste.").p("Dans mon expérience précédente, j'ai… Donnez un exemple précis qui prouve que vous savez faire ce qui est demandé.").p("Je serais heureux de vous présenter mon parcours lors d'un entretien.").p("Je vous prie d'agréer, Madame, Monsieur, l'expression de mes salutations distinguées.",ParaBottomMargin=700).p("Prénom Nom").fin("motivation","Lettre de motivation","Travail")
    w=W("sauge"); w.p("Compte rendu de réunion","Title").p("Sujet · Date · Lieu","Subtitle").table([["Présents","Noms des personnes présentes"],["Absents","Noms des personnes excusées"],["Animation","Nom"]],(1,4),tete=False).p("Points abordés","Heading 1").p("Premier point","Heading 2").p("Ce qui a été dit, en deux phrases.").p("Deuxième point","Heading 2").p("Ce qui a été dit, en deux phrases.").p("À faire","Heading 1").table([["Action","Qui","Pour quand"],["Décrire l'action","Nom","Date"],["Décrire l'action","Nom","Date"],["Décrire l'action","Nom","Date"]],(4,2,2)).p("Prochaine réunion","Heading 1").p("Date, heure et lieu.").fin("reunion","Compte rendu","Travail")
    w=W("lavande"); w.p("Facture","Title").p("N° 2026-001 · 1er janvier 2026","Subtitle").table([["De","Pour"],["Votre nom ou entreprise\nAdresse\nSIRET 000 000 000 00000","Nom du client\nAdresse\nCode postal, Ville"]],(1,1),zebre=False,lignes=False).p("","Text body").table([["Description","Quantité","Prix","Total"],["Prestation ou produit","1","100,00 €","100,00 €"],["Prestation ou produit","2","50,00 €","100,00 €"],["","","",""],["Total à payer","","","200,00 €"]],(5,2,2,2),droite=(1,2,3)).p("Paiement","Heading 1").p("À régler sous 30 jours par virement. IBAN : FR00 0000 0000 0000 0000 0000 000.").p("TVA non applicable, article 293 B du CGI. À adapter à votre situation.","Text body",CharColor=0x7D7690).fin("facture","Facture","Travail")
    w=W("terre"); w.p("Devis","Title").p("N° 2026-001 · Valable 30 jours","Subtitle").table([["Entreprise","Client"],["Votre nom\nAdresse\nTéléphone","Nom du client\nAdresse\nTéléphone"]],(1,1),zebre=False,lignes=False).p("Travaux proposés","Heading 1").table([["Description","Quantité","Prix","Total"],["Première étape","1","250,00 €","250,00 €"],["Deuxième étape","3","80,00 €","240,00 €"],["Total","","","490,00 €"]],(5,2,2,2),droite=(1,2,3)).p("Conditions","Heading 1").p("Délai, acompte demandé, garanties.").p("Bon pour accord","Heading 2").p("Date et signature du client :").fin("devis","Devis","Travail")
    # --- courrier et maison
    w=W("epure","Helvetica Neue","Helvetica Neue",11,2500); w.p("Prénom Nom\nAdresse\nCode postal, Ville").p("Destinataire\nAdresse\nCode postal, Ville","Text body",ParaAdjust=R).p("À Ville, le 1er janvier 2026","Text body",ParaAdjust=R,ParaBottomMargin=500).p("Objet : …","Text body",CharWeight=150.0).p("Lettre recommandée avec avis de réception","Text body",CharColor=0x6E6E73,ParaBottomMargin=400).p("Madame, Monsieur,").p("Exposez les faits : dates, références, ce qui s'est passé.").p("Dites clairement ce que vous demandez et sous quel délai.").p("Je vous prie d'agréer, Madame, Monsieur, mes salutations distinguées.",ParaBottomMargin=700).p("Signature").fin("lettre","Lettre officielle","Maison")
    w=W("miel","Georgia","Georgia",11); w.p("Tarte aux pommes","Title").p("6 personnes · 20 min de préparation · 35 min de cuisson","Subtitle").p("Ingrédients","Heading 1").liste(["1 pâte brisée","5 pommes","80 g de sucre","40 g de beurre","1 pincée de cannelle"]).p("Préparation","Heading 1").liste(["Préchauffez le four à 180 °C.","Étalez la pâte dans le moule et piquez-la.","Épluchez les pommes et coupez-les en lamelles.","Disposez-les, puis ajoutez le sucre, le beurre et la cannelle.","Enfournez 35 minutes."],True).p("Astuce","Heading 1").p("Servez tiède, avec une boule de glace à la vanille.","Quotations").fin("recette","Recette","Maison")
    w=W("poudre","Didot","Avenir Next",13,3000,True); C=CENTER; w.p("","Text body",ParaBottomMargin=2500).p("Vous êtes invités","Subtitle").p("Anniversaire de Lina","Title",CharHeight=44.0,ParaBottomMargin=900).p("Samedi 14 mars 2026","Heading 1",ParaAdjust=C).p("à partir de 18 heures","Text body",ParaAdjust=C,ParaBottomMargin=900).p("12 rue des Lilas, Lyon","Heading 2",ParaAdjust=C).p("Un buffet, de la musique et beaucoup de gâteau.","Text body",ParaAdjust=C,ParaBottomMargin=1200).p("Réponse avant le 1er mars au 06 00 00 00 00","Text body",ParaAdjust=C,CharColor=0x8F7780).fin("invitation","Invitation","Maison")
    w=W("lavande"); w.p("Ma journée","Title").p("Date","Subtitle").p("Mes trois priorités","Heading 1").liste(["La plus importante","La deuxième","La troisième"],True).p("Déroulé","Heading 1").table([["Moment","Ce que je fais"],["Matin","\n"],["Midi","\n"],["Après-midi","\n"],["Soir","\n"]],(1,4)).p("À ne pas oublier","Heading 1").liste(["","",""]).p("Une bonne chose aujourd'hui","Heading 1").p("…").fin("journee","Ma journée","Maison")
    w=W("ocean"); w.p("Voyage à …","Title").p("Du … au …","Subtitle").p("Réservations","Heading 1").table([["Quoi","Quand","Référence"],["Aller","",""],["Logement","",""],["Retour","",""]],(2,2,2)).p("Jour par jour","Heading 1").table([["Jour","Programme"],["1","\n"],["2","\n"],["3","\n"]],(1,5)).p("Dans la valise","Heading 1").liste(["Papiers et billets","Chargeurs","Trousse de toilette"]).fin("voyage","Carnet de voyage","Maison")
    w=W("terre","Futura","Avenir Next",11); w.p("La gazette","Title",CharHeight=40.0).p("Numéro 1 · Janvier 2026","Subtitle").p("À la une","Heading 1").p("Le titre de votre grand article","Heading 2").p("Racontez l'essentiel dès les premières lignes : qui, quoi, où, quand et pourquoi. Ajoutez ensuite les détails, un témoignage, un chiffre.").p("« Une phrase forte tirée de l'article. »","Quotations").p("En bref","Heading 1").table([["Agenda","À lire","Merci"],["Les dates à retenir ce mois-ci.","Un livre, un film ou un lien à partager.","Les personnes qui ont aidé."]],(1,1,1),zebre=False).p("Le mot de la fin","Heading 1").p("Quelques lignes pour vos lecteurs.").fin("gazette","Lettre d'information","Maison")
class K:
    def __init__(s,pal,f="Avenir Next"):
        s.d=neuf("scalc"); s.f=s.d.Sheets.getByIndex(0); s.k=P[pal]; c=s.d.StyleFamilies.getByName("CellStyles").getByName("Default"); mets(c,CharFontName=f,CharHeight=11.0,CharColor=s.k[0],VertJustify=2)
        s.d.CurrentController.ShowGrid=False; g=s.d.StyleFamilies.getByName("PageStyles").getByName("Default"); mets(g,HeaderIsOn=False,FooterIsOn=False,ScaleToPagesX=1,ScaleToPagesY=0,LeftMargin=1500,RightMargin=1500,TopMargin=1500)
        s.eur=s.fmt("# ##0,00 [$€-40C]"); s.pct=s.fmt("0%")
    def fmt(s,m):
        from com.sun.star.lang import Locale
        n=s.d.NumberFormats; l=Locale("fr","FR",""); m=m.replace(" ##0"," ##0"); k=n.queryKey(m,l,False); return k if k!=-1 else n.addNew(m,l)
    def titre(s,t,q=""):
        c=s.f.getCellByPosition(1,1); c.String=t; mets(c,CharHeight=24.0,CharWeight=150.0,CharColor=s.k[1]); c=s.f.getCellByPosition(1,2); c.String=q; mets(c,CharColor=s.k[5]); s.f.Rows.getByIndex(1).Height=1200; s.f.Columns.getByIndex(0).Width=800; return s
    def met(s,x,y,l,tete=True,h=700):
        z=trait(s.k[4],18)
        for j,r in enumerate(l):
            s.f.Rows.getByIndex(y+j).Height=h
            for i,m in enumerate(r):
                c=s.f.getCellByPosition(x+i,y+j)
                if isinstance(m,str): (setattr(c,"Formula",m) if m.startswith("=") else setattr(c,"String",m))
                elif m is not None: c.Value=m
                c.BottomBorder2=z; mets(c,ParaIndent=200)
                if tete and j==0 and len(l)>1 and (l[1][i] is None or isinstance(l[1][i],(int,float)) or (str(l[1][i]).startswith("=") and "Terminé" not in l[1][i])): c.HoriJustify=uno.Enum("com.sun.star.table.CellHoriJustify","RIGHT")
                if tete and j==0: mets(c,CellBackColor=s.k[2],CharColor=0xFFFFFF,CharWeight=150.0)
                elif j%2==0: c.CellBackColor=s.k[3]
        return s
    def larg(s,*l):
        for i,w in enumerate(l): s.f.Columns.getByIndex(i+1).Width=w
        return s
    def style(s,r,**k): mets(s.f.getCellRangeByName(r),**k); return s
    def fin(s,n,t,fam="Tableaux"): fini(s.d,n,t,fam,"ots","calc8_template","calc_pdf_Export")
G=150.0
def tableaux():
    k=K("sauge"); k.titre("Budget du mois","Remplissez les colonnes Prévu et Réel, le reste se calcule.").met(1,4,[["Poste","Prévu","Réel","Écart"]]+[[a,b,c,"=C%d-D%d"%(i+6,i+6)] for i,(a,b,c) in enumerate((("Logement",650,650),("Courses",300,280),("Transports",75,75),("Abonnements",45,52),("Sorties",120,95),("Santé",30,0),("Épargne",150,150)))]+[["Total","=SUM(C6:C12)","=SUM(D6:D12)","=C13-D13"]]).larg(5200,3200,3200,3200).style("C6:E13",NumberFormat=k.eur).style("B13:E13",CharWeight=G)
    k.met(1,15,[["Revenus du mois",1600],["Il me reste","=C16-D13"]],False).style("C16:C17",NumberFormat=k.eur,CharWeight=G); k.fin("budget","Budget du mois")
    k=K("ocean"); k.titre("Mes dépenses","Une ligne par achat. Le total suit tout seul.").met(1,4,[["Date","Quoi","Catégorie","Montant"]]+[["01/01/2026","Boulangerie","Courses",4.2],["02/01/2026","Billet de train","Transports",18.5]]+[["","","",None]]*14+[["Total","","","=SUM(E6:E21)"]]).larg(3200,5600,4000,3000).style("E6:E22",NumberFormat=k.eur).style("B22:E22",CharWeight=G).fin("depenses","Suivi des dépenses")
    j=["Lundi","Mardi","Mercredi","Jeudi","Vendredi","Samedi","Dimanche"]
    k=K("lavande"); k.titre("Ma semaine","Semaine du …").met(1,4,[[""]+j]+[["%d h"%h]+[""]*7 for h in range(8,21)],h=850).larg(1700,*[3000]*7).style("B6:B18",CharWeight=G,CharColor=P["lavande"][2]); mets(k.d.StyleFamilies.getByName("PageStyles").getByName("Default"),IsLandscape=True,Width=29700,Height=21000); k.fin("semaine","Planning de la semaine")
    k=K("nuit"); k.titre("Notes et moyennes","Les moyennes tiennent compte des coefficients.").met(1,4,[["Matière","Coefficient","Note 1","Note 2","Note 3","Moyenne"]]+[[m,c,a,b,None,'=IFERROR(AVERAGE(D%d:F%d);"")'%(i+6,i+6)] for i,(m,c,a,b) in enumerate((("Français",3,13,15),("Mathématiques",4,11,14),("Histoire",3,16,12),("Anglais",2,15,17),("Sciences",3,12,13),("Sport",1,16,18)))]+[["Moyenne générale","","","","","=SUMPRODUCT(C6:C11;G6:G11)/SUM(C6:C11)"]]).larg(5200,3000,2500,2500,2500,3000).style("G6:G12",NumberFormat=k.fmt("0,00"),CharWeight=G).style("B12:G12",CharWeight=G).fin("moyennes","Notes et moyennes")
    k=K("poudre"); k.titre("Mes habitudes","Mettez un x chaque jour où c'est fait.").met(1,4,[["Habitude"]+[x[:3] for x in j]+["Réussite"]]+[[a]+["x" if (i*3+n)%4 else "" for n in range(7)]+['=COUNTIF(C%d:I%d;"x")/7'%(i+6,i+6)] for i,a in enumerate(("Boire de l'eau","Marcher 30 minutes","Lire","Se coucher tôt","Ranger 10 minutes","Méditer"))]).larg(5600,*[1500]*7,2600).style("C6:I11",HoriJustify=2).style("J6:J11",NumberFormat=k.pct,CharWeight=G).fin("habitudes","Suivi d'habitudes")
    k=K("epure"); k.titre("Suivi de projet","Avancement de chaque étape.").met(1,4,[["Étape","Responsable","Début","Fin","Avancement","État"]]+[[a,"Nom","","",v,'=IF(F%d>=1;"Terminé";IF(F%d>0;"En cours";"À faire"))'%(i+6,i+6)] for i,(a,v) in enumerate((("Préparer",1),("Concevoir",.6),("Réaliser",.2),("Tester",0),("Livrer",0)))]+[["Ensemble","","","","=AVERAGE(F6:F10)",""]]).larg(5600,3600,2800,2800,3000,3000).style("F6:F11",NumberFormat=k.pct).style("B11:G11",CharWeight=G).fin("projet","Suivi de projet")
    k=K("terre"); k.titre("Inventaire","Le stock à commander apparaît dans la dernière colonne.").met(1,4,[["Article","En stock","Minimum","Prix","Valeur","À commander"]]+[[a,b,c,p,"=C%d*E%d"%(i+6,i+6),"=MAX(0;D%d-C%d)"%(i+6,i+6)] for i,(a,b,c,p) in enumerate((("Article 1",12,5,4.5),("Article 2",3,10,2.2),("Article 3",25,8,1.1),("Article 4",0,4,15),("Article 5",7,6,8)))]+[["Total","","","","=SUM(F6:F10)","=SUM(G6:G10)"]]).larg(5200,2600,2600,2800,3000,3200).style("E6:F11",NumberFormat=k.eur).style("B11:G11",CharWeight=G).fin("inventaire","Inventaire")
    k=K("miel"); k.titre("Comparer avant d'acheter","Notez chaque critère de 0 à 10.").met(1,4,[["Critère","Importance","Choix A","Choix B","Choix C"]]+[[a,b,c,d,e] for a,b,c,d,e in(("Prix",5,7,5,9),("Qualité",4,8,9,5),("Facilité",3,6,8,7),("Garantie",2,7,8,4))]+[["Note sur 10","","=SUMPRODUCT($C6:$C9;D6:D9)/SUM($C6:$C9)","=SUMPRODUCT($C6:$C9;E6:E9)/SUM($C6:$C9)","=SUMPRODUCT($C6:$C9;F6:F9)/SUM($C6:$C9)"]]).larg(5600,3200,2800,2800,2800).style("D10:F10",NumberFormat=k.fmt("0,0")).style("B10:F10",CharWeight=G).fin("comparer","Comparateur")
def diapos():
    def deck(n,t,pal,f,pages):
        d=neuf("simpress"); e,ti,a,cl,do,se=P[pal]; m=d.MasterPages.getByIndex(0); m.Width=28000; m.Height=15750
        b=d.createInstance("com.sun.star.drawing.Background"); mets(b,FillStyle=SOLID,FillColor=cl); m.Background=b
        st=d.StyleFamilies.getByName(m.Name); mets(st.getByName("title"),CharFontName=f,CharColor=ti,CharWeight=150.0,CharHeight=36.0)
        for x in st.ElementNames:
            if x.startswith("outline") or x=="subtitle": mets(st.getByName(x),CharFontName=f,CharColor=e,CharHeight=20.0)
        for i,(h,l) in enumerate(pages):
            if i: d.DrawPages.insertNewByIndex(i-1)
            g=d.DrawPages.getByIndex(i); g.Layout=0 if i==0 else 1
            r=d.createInstance("com.sun.star.drawing.RectangleShape"); g.add(r); mets(r,FillColor=a,LineStyle=SANS); r.setPosition(Point(2000,6900 if i==0 else 1700)); r.setSize(Size(1800,120))
            q=[g.getByIndex(z) for z in range(g.Count)]; T=[z for z in q if z.supportsService("com.sun.star.presentation.TitleTextShape")]; B=[z for z in q if z.ShapeType.endswith(("OutlinerShape","SubtitleShape"))]
            T[0].String=h; T[0].setPosition(Point(2000,3600 if i==0 else 1900)); T[0].setSize(Size(24000,3000 if i==0 else 2000)); mets(T[0],ParaAdjust=LEFT)
            if i==0: mets(T[0],CharHeight=48.0)
            print(len(B),end=""); B[0].String="\n".join(l); B[0].setPosition(Point(2000,7500 if i==0 else 4600)); B[0].setSize(Size(24000,3000 if i==0 else 9500)); mets(B[0],ParaAdjust=LEFT,TextVerticalAdjust=uno.Enum("com.sun.star.drawing.TextVerticalAdjust","TOP"))
        fini(d,n,t,"Présentations","otp","impress8_template","impress_pdf_Export")
    deck("expose","Exposé","nuit","Avenir Next",[("Titre de l'exposé",["Votre nom · Classe · Date"]),("Le plan",["Première partie","Deuxième partie","Troisième partie"]),("Première partie",["L'idée principale en une phrase","Un exemple précis","Un chiffre ou une date"]),("Deuxième partie",["L'idée principale en une phrase","Un exemple précis"]),("Troisième partie",["L'idée principale en une phrase","Un exemple précis"]),("Conclusion",["Ce qu'il faut retenir","La réponse à la question de départ"]),("Merci",["Des questions ?","Sources : …"])])
    deck("projet_oral","Présenter un projet","terre","Futura",[("Nom du projet",["Une phrase qui dit à quoi il sert"]),("Le problème",["Qui est concerné ?","Qu'est-ce qui ne va pas aujourd'hui ?"]),("Notre idée",["Ce que l'on propose","Ce qui change pour les gens"]),("Comment ça marche",["Étape 1","Étape 2","Étape 3"]),("Budget et calendrier",["Ce qu'il faut","Quand on commence"]),("La suite",["Ce que nous attendons de vous"])])
    deck("cours","Support de cours","sauge","Avenir Next",[("Titre du cours",["Matière · Niveau"]),("Objectifs",["À la fin, vous saurez…","Vous serez capables de…"]),("Rappel",["Ce que l'on a vu la dernière fois"]),("Notion clé",["Définition","Exemple","Contre-exemple"]),("Exercice",["Consigne","Temps : 10 minutes"]),("À retenir",["Trois phrases à noter"])])
    deck("souvenirs","Album souvenir","poudre","Didot",[("Nos souvenirs",["Lieu · Année"]),("Le départ",["Ajoutez une photo et une petite phrase"]),("Les plus beaux moments",["Moment 1","Moment 2","Moment 3"]),("À refaire",["Ce que l'on a envie de revivre"])])
q=sys.argv[1:] or ["e","t","d"]
if "e" in q: ecrits()
if "t" in q: tableaux()
if "d" in q: diapos()
json.dump(L,open(O+"/liste.json","w"),ensure_ascii=False,indent=0)
