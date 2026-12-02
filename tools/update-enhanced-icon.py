#!/usr/bin/env python3
"""Render the native E+ vector badge and compatibility icon sizes. Requires Pillow.
No application compilation, signing or packaging is performed.
Run from the repository root after installing Pillow in your Python environment.
"""
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
DESIGN = ROOT / 'design/icon-layers'
ICON = ROOT / 'app/RAMP/AppIcon.icon'
SIZE = 1024
E = [(740,778),(803,778),(803,796),(761,796),(761,815),(797,815),
     (797,833),(761,833),(761,854),(803,854),(803,872),(740,872)]

svg = '''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024" role="img" aria-label="Enhanced E plus badge">
  <defs>
    <linearGradient id="mint" x1="0" y1="0" x2="0" y2="1">
      <stop stop-color="#b5fff1"/><stop offset="1" stop-color="#32b8ee"/>
    </linearGradient>
  </defs>
  <rect x="700" y="734" width="236" height="178" rx="54" fill="url(#mint)" stroke="#10213b" stroke-width="8"/>
  <rect x="707" y="741" width="222" height="164" rx="47" fill="none" stroke="#efffff" stroke-opacity=".65" stroke-width="3"/>
  <path d="M740 778H803V796H761V815H797V833H761V854H803V872H740Z" fill="#10213b"/>
  <path d="M848 796H865V817H886V834H865V855H848V834H827V817H848Z" fill="#10213b"/>
</svg>
'''
(DESIGN / 'enhanced-badge.svg').write_text(svg)

# Rasterize this fixed geometric badge at 2x, then downsample for clean edges.
S = 2
mask = Image.new('L', (SIZE*S, SIZE*S))
d = ImageDraw.Draw(mask)
d.rounded_rectangle((700*S,734*S,936*S,912*S), radius=54*S, fill=255)
gradient = Image.new('RGBA',mask.size)
g = ImageDraw.Draw(gradient)
for y in range(734*S,913*S):
    t = max(0,min(1,(y/S-734)/178))
    color = tuple(round(a+(b-a)*t) for a,b in zip((181,255,241),(50,184,238)))+(255,)
    g.line((700*S,y,936*S,y),fill=color)
gradient.putalpha(mask)
badge = Image.new('RGBA',mask.size)
shadow = Image.new('RGBA',mask.size,(0,0,0,0))
shadow.putalpha(mask.filter(ImageFilter.GaussianBlur(12*S)).point(lambda v:round(v*.4)))
badge.alpha_composite(shadow,(0,10*S))
badge.alpha_composite(gradient)
d = ImageDraw.Draw(badge)
d.rounded_rectangle((700*S,734*S,936*S,912*S),radius=54*S,outline='#10213b',width=8*S)
d.rounded_rectangle((707*S,741*S,929*S,905*S),radius=47*S,outline=(239,255,255,165),width=3*S)
d.polygon([(x*S,y*S) for x,y in E], fill='#10213b')
d.polygon([(x*S,y*S) for x,y in [(848,796),(865,796),(865,817),(886,817),(886,834),(865,834),(865,855),(848,855),(848,834),(827,834),(827,817),(848,817)]],fill='#10213b')
badge = badge.resize((SIZE,SIZE),Image.Resampling.LANCZOS)
badge.save(ICON / 'Assets/enhanced-badge.png')

config = json.loads((ICON / 'icon.json').read_text())
config['groups'] = [group for group in config['groups'] if not any(layer.get('name')=='enhanced-badge' for layer in group['layers'])]
config['groups'].insert(0, {
    'layers':[{'glass':False,'image-name':'enhanced-badge.png','name':'enhanced-badge'}],
    'shadow':{'kind':'none','opacity':0.5},'specular':True,
    'translucency':{'enabled':False,'value':0.5}})
(ICON / 'icon.json').write_text(json.dumps(config,indent=2)+'\n')

# This source is the untouched original compatibility icon, with the system safe-area inset.
base = Image.open(ROOT / 'design/AppIcon-1024.png').convert('RGBA')
compat_badge = Image.new('RGBA',(SIZE,SIZE))
compat_badge.alpha_composite(badge.resize((824,804),Image.Resampling.LANCZOS),(100,110))
base.alpha_composite(compat_badge)
assets = ROOT / 'app/RAMP/Assets.xcassets/AppIcon.appiconset'
for entry in json.loads((assets/'Contents.json').read_text())['images']:
    side = int(entry['size'].split('x')[0])*int(entry['scale'][0])
    base.resize((side,side),Image.Resampling.LANCZOS).save(assets/entry['filename'])
base.save(DESIGN / 'enhanced-compatibility-1024.png')

# Preview uses the actual compatibility icon, including its original rounded safe-area shape.
base.resize((512,512),Image.Resampling.LANCZOS).save(DESIGN/'enhanced-preview-512.png')
print('Updated separate Icon Composer badge, editable SVG and every compatibility icon size.')
