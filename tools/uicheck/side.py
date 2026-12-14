"""Puts the DOM shot (left) and the Clay shot (right) side by side, half size.
Usage: python3 side.py <dom.png> <clay.tga> <out.png>"""
import sys
from PIL import Image

a = Image.open(sys.argv[1]).convert('RGB')
b = Image.open(sys.argv[2]).convert('RGB')
im = Image.new('RGB', (a.width + b.width + 20, max(a.height, b.height)), (255, 0, 0))
im.paste(a, (0, 0))
im.paste(b, (a.width + 20, 0))
im.resize((im.width // 2, im.height // 2)).save(sys.argv[3])
