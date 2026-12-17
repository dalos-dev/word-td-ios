"""Render the harness's frame dumps with a browser canvas, to look at the screens the phone will draw."""
import sys, json, glob, os, base64, io, asyncio
from PIL import Image
from playwright.async_api import async_playwright
d = sys.argv[1]; only = sys.argv[2:]
frames = sorted(glob.glob(d + '/*.json')); frames = [f for f in frames if not f.endswith('save.json')]
if only: frames = [f for f in frames if any(o in f for o in only)]
JS = '''
async function draw(fr){const cv=document.getElementById('c');const g=cv.getContext('2d');g.setTransform(2,0,0,2,0,0);g.imageSmoothingEnabled=false;
const col=(c,a)=>`rgba(${(c>>16)&255},${(c>>8)&255},${c&255},${a})`;
const rr=(x,y,w,h,r)=>{g.beginPath();r=Math.min(r,w/2,h/2);g.moveTo(x+r,y);g.arcTo(x+w,y,x+w,y+h,r);g.arcTo(x+w,y+h,x,y+h,r);g.arcTo(x,y+h,x,y,r);g.arcTo(x,y,x+w,y,r);g.closePath()};
const imgs={};for(const k in fr.images){const im=new Image();im.src=fr.images[k].png;await im.decode();imgs[k]=im}
for(const c of fr.cmds){
 if(c.k==0){g.fillStyle=col(c.c,c.a);if(c.r>0){rr(c.x,c.y,c.w,c.h,c.r);g.fill()}else g.fillRect(c.x,c.y,c.w,c.h)}
 else if(c.k==1){g.strokeStyle=col(c.c,c.a);g.lineWidth=c.lw;rr(c.x+.5,c.y+.5,c.w-1,c.h-1,c.r);g.stroke()}
 else if(c.k==2){let z=c.z;const fam=c.f==1?'Besley, serif':'Atkinson, sans-serif';g.font=`${c.wt} ${z}px ${fam}`;while(g.measureText(c.s).width>c.w&&z>5){z-=.5;g.font=`${c.wt} ${z}px ${fam}`}
   g.fillStyle=col(c.c,c.a);g.textBaseline='middle';g.textAlign=['left','center','right'][c.al];g.fillText(c.s,c.al==0?c.x:c.al==1?c.x+c.w/2:c.x+c.w,c.y+c.h/2+z*0.04)}
 else if(c.k==3){g.globalAlpha=c.a;g.drawImage(imgs[c.s],c.x,c.y,c.w,c.h);g.globalAlpha=1}
 else if(c.k==4){g.strokeStyle=col(c.c,c.a);g.lineWidth=c.lw;g.setLineDash(c.d>0?[c.d,c.d]:[]);g.beginPath();g.moveTo(c.x,c.y);g.lineTo(c.w,c.h);g.stroke();g.setLineDash([])}
}}'''
FONT = ''.join("@font-face{font-family:%s;font-weight:%d;src:url(file:///home/claude/ios/app/Resources/Fonts/%s.ttf)}" % f for f in (('Atkinson',500,'AtkinsonHyperlegible-Regular'),('Atkinson',700,'AtkinsonHyperlegible-Bold'),('Atkinson',800,'AtkinsonHyperlegible-Bold'),('Besley',500,'Besley-Medium'),('Besley',700,'Besley-ExtraBold'),('Besley',800,'Besley-ExtraBold')))
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(); pg = await b.new_page(viewport={'width': 844, 'height': 390}, device_scale_factor=1)
        await pg.set_content('<style>%s body{margin:0}</style><canvas id=c width=1688 height=780 style="width:844px;height:390px"></canvas><span style="font-family:Atkinson;font-weight:800">a</span><span style="font-family:Atkinson;font-weight:500">a</span><span style="font-family:Besley;font-weight:800">a</span><span style="font-family:Besley;font-weight:500">a</span><script>%s</script>' % (FONT, JS))
        await pg.evaluate('document.fonts.ready')
        for f in frames:
            fr = json.load(open(f))
            for k, im in fr['images'].items():
                raw = open(d + '/' + im['f'], 'rb').read(); buf = io.BytesIO(); Image.frombytes('RGBA', (im['w'], im['h']), raw).save(buf, 'PNG')
                im['png'] = 'data:image/png;base64,' + base64.b64encode(buf.getvalue()).decode()
            await pg.evaluate('fr => draw(fr)', fr)
            data = await pg.evaluate("document.getElementById('c').toDataURL('image/png')")
            open(f[:-5] + '.png', 'wb').write(base64.b64decode(data.split(',')[1]))
        await b.close()
asyncio.run(main())
