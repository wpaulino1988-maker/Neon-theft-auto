# pack_pictures.py <people dir> [strip]: graphics-card formats for the people's pictures.
# strip: for Git. A record whose checksum matches the picture inside the .glb makes Godot believe the picture is already
# unpacked, and one without a checksum that it is ours to keep; either way a fresh copy would load it uncompressed.
import sys,glob,re
for f in glob.glob(sys.argv[1]+'/*.png.import'):
    s=t=open(f).read(); rel='_relief' in f
    s=re.sub(r'compress/mode=\d','compress/mode=2',s); s=re.sub(r'compress/normal_map=\d','compress/normal_map=%d'%(1 if rel else 2),s); s=re.sub(r'detect_3d/compress_to=\d','detect_3d/compress_to=0',s)
    if len(sys.argv)>2:
        s=re.sub(r'generator_parameters=\{.*?\}\n','',s,flags=re.S); s=s.replace('\n[deps]','generator_parameters={\n"md5": "%s"\n}\n\n[deps]'%('0'*32),1)
    if s!=t: open(f,'w').write(s)
