// ---------- Déplacer, agrandir, tourner des objets posés sur une feuille ou une diapositive
class Planche{
  constructor(el,o){this.el=el;this.o=o;this.s=null;el.addEventListener('pointerdown',e=>this.bas(e))}
  dessine(){const l=this.o.liste(),z=this.o.z();if(this.s&&!l.includes(this.s))this.s=null;
    this.el.replaceChildren(...l.map((g,i)=>{const d=document.createElement('div');d.className='ob'+(g===this.s?' on':'');d.dataset.i=i;Object.assign(d.style,{left:g.px*z+'px',top:g.py*z+'px',width:g.w*z+'px',height:g.h*z+'px'});if(g.k!=='forme'&&g.r)d.style.transform=`rotate(${g.r}deg)`;this.o.rendu(g,d,z);return d}));if(this.s)this.cadre()}
  noeud(){return this.el.querySelector(`.ob[data-i="${this.o.liste().indexOf(this.s)}"]`)}
  cadre(){this.el.querySelector('.cadre')?.remove();const g=this.s,z=this.o.z();if(!g)return;const c=document.createElement('div');c.className='cadre';Object.assign(c.style,{left:g.px*z+'px',top:g.py*z+'px',width:g.w*z+'px',height:g.h*z+'px',transform:g.r?`rotate(${g.r}deg)`:''});
    c.innerHTML=['nw','n','ne','e','se','s','sw','w'].map(p=>`<i data-p="${p}"></i>`).join('')+(this.o.tourne?`<i data-p="r"></i>`:'');this.el.append(c)}
  prends(g){if(this.s===g)return;this.s=g;for(const d of this.el.querySelectorAll('.ob'))d.classList.toggle('on',this.o.liste()[d.dataset.i]===g);this.cadre();this.o.choisi(g)}
  bas(e){const p=e.target.closest('.cadre i'),d=e.target.closest('.ob');if(!p&&!d)return;const g=p?this.s:this.o.liste()[d.dataset.i];if(!g||this.o.fige?.(g,e))return;
    if(!p&&e.pointerType==='touch'&&g!==this.s){ // au doigt : un tap choisit, un glissement fait défiler
      const f=v=>{removeEventListener('pointerup',f);removeEventListener('pointercancel',f);if(v.type==='pointerup'&&Math.hypot(v.clientX-e.clientX,v.clientY-e.clientY)<9){this.prends(g);this.o.tape?.(g,v,false)}};addEventListener('pointerup',f);addEventListener('pointercancel',f);return}
    e.preventDefault();const deja=g===this.s;this.prends(g);const z=this.o.z()*(this.o.zoomCss?.()||1),o={...g},X=e.clientX,Y=e.clientY,m=p?.dataset.p,an=(g.r||0)*Math.PI/180;let bouge=false;
    const va=v=>{if(v.pointerId!==e.pointerId)return;let dx=(v.clientX-X)/z,dy=(v.clientY-Y)/z;if(!bouge&&Math.hypot(dx,dy)<3/z)return;bouge=true;
      if(m==='r'){const b=this.el.getBoundingClientRect(),q=this.o.z()*(this.o.zoomCss?.()||1),cx=b.left+(o.px+o.w/2)*q,cy=b.top+(o.py+o.h/2)*q;let a=Math.atan2(v.clientY-cy,v.clientX-cx)*180/Math.PI+90;const s=Math.round(a/45)*45;if(Math.abs(a-s)<4)a=s;g.r=((Math.round(a)%360)+360)%360}
      else if(m){const c=Math.cos(-an),s=Math.sin(-an),lx=dx*c-dy*s,ly=dx*s+dy*c;let w=o.w,h=o.h;if(/e/.test(m))w+=lx;if(/w/.test(m))w-=lx;if(/s/.test(m))h+=ly;if(/n/.test(m))h-=ly;w=Math.max(16,w);h=Math.max(FO[g.n]||g.k!=='forme'?16:4,h);
        if(m.length===2&&(g.k==='image'||v.shiftKey)){const k=Math.max(w/o.w,h/o.h);w=o.w*k;h=o.h*k}const mx=(w-o.w)/2*(/w/.test(m)?-1:/e/.test(m)?1:0),my=(h-o.h)/2*(/n/.test(m)?-1:/s/.test(m)?1:0),C=Math.cos(an),S=Math.sin(an);
        g.w=w;g.h=h;g.px=o.px+o.w/2+mx*C-my*S-w/2;g.py=o.py+o.h/2+mx*S+my*C-h/2}
      else{g.px=o.px+dx;g.py=o.py+dy;if(this.o.aimant)this.o.aimant(g)}
      const n=this.noeud();if(n){Object.assign(n.style,{left:g.px*this.o.z()+'px',top:g.py*this.o.z()+'px'});if(m){n.style.width=g.w*this.o.z()+'px';n.style.height=g.h*this.o.z()+'px';if(g.k!=='forme')n.style.transform=g.r?`rotate(${g.r}deg)`:'';n.replaceChildren();this.o.rendu(g,n,this.o.z())}}this.cadre()};
    const fin=v=>{if(v.pointerId!==e.pointerId)return;removeEventListener('pointermove',va);removeEventListener('pointerup',fin);removeEventListener('pointercancel',fin);this.o.guides?.();if(bouge)this.o.fini(g);else if(!p)this.o.tape?.(g,v,deja)};
    addEventListener('pointermove',va);addEventListener('pointerup',fin);addEventListener('pointercancel',fin)}}
