"""RenderDoc'un çağrı listesini programın kendi günlüğüyle karşılaştırır.

    python3 -I examples/renderdoc-karsilastir.py PROGRAM.txt KARE.xml

Gölgelendirici kaynaklarını ve kare içindeki OpenGL çağrılarını (sıra, ad,
argüman adları ve değerleri) karşılaştırır.  Çıkış: 0 aynı, 3 farklı ya da
RenderDoc listesi okunamıyor, 2 program günlüğü okunamadı.
"""
import pathlib
import sys
import xml.etree.ElementTree as ET


def program(path):
    lines = path.read_text("ascii").splitlines()
    if lines[-1] != "SON":
        raise ValueError("program günlüğü yarım")
    rows = [line.split(" ") for line in lines]
    return ([(r[1], bytes.fromhex(r[2]).decode("ascii")) for r in rows if r[0] == "SHADER"],
            [tuple(r[1:]) for r in rows if r[0] == "CAGRI"])


def value(node):
    """Değerin yazılı hâli, yuvarlanmadan; enum için adı ve sayısı."""
    if node.tag == "enum":
        return f"{node.attrib['string']}={node.text}"
    if node.tag in ("int", "uint", "float"):
        return node.text
    return f"<{node.tag}>"          # beklenmeyen tür: hiçbir günlük satırına uymaz


def renderdoc(path):
    chunks = list(ET.parse(path).getroot().find("chunks"))
    if [c.attrib["chunkIndex"] for c in chunks] != [str(i) for i in range(len(chunks))]:
        raise ValueError("kayıt sırası eksik veya yinelenen")
    names = [c.attrib["name"] for c in chunks]
    start, end = "Internal::Beginning of Capture", "Internal::End of Capture"
    if names.count(start) != 1 or names.count(end) != 1 or names[-1] != end:
        raise ValueError("tam bir kare başlangıcı ve sonu bekleniyordu")
    shaders, calls, kinds = [], [], {}
    for index, (name, chunk) in enumerate(zip(names, chunks)):
        if index > names.index(start):
            if not name.startswith("Internal::"):
                calls.append((name, *(f"{n.attrib['name']}={value(n)}" for n in chunk
                                      if n.attrib["name"] != "DebugMessages")))
        elif name == "glCreateShader":
            kinds[chunk.find("ResourceId").text] = value(chunk.find("enum"))
        elif name == "glShaderSource":
            sources = [s.text or "" for s in chunk.find("array[@name='sources']")]
            if chunk.find("int[@name='count']").text != str(len(sources)):
                raise ValueError("gölgelendirici parça sayısı tutmuyor")
            shaders.append((kinds[chunk.find("ResourceId").text], "".join(sources)))
    return shaders, calls


def main():
    try:
        left = program(pathlib.Path(sys.argv[1]))
        if not left[0] or not left[1]:
            raise ValueError("programın günlüğü boş")
    except (OSError, ValueError, LookupError, TypeError, AttributeError, ET.ParseError) as error:
        print(f"renderdoc-karsilastir: {type(error).__name__}: {error}", file=sys.stderr)
        return 2
    try:
        right = renderdoc(pathlib.Path(sys.argv[2]))
    except (OSError, ValueError, LookupError, TypeError, AttributeError, ET.ParseError) as error:
        print(f"FARKLI: RenderDoc listesi okunamadı: {type(error).__name__}: {error}")
        return 3
    for tool, x, y in (("program", left, right), ("RenderDoc", right, left)):
        for kind, source in x[0]:
            if (kind, source) not in y[0]:
                print(f"yalnız {tool}: {kind} kaynağı ({len(source)} karakter)")
        for call in x[1]:
            if call not in y[1]:
                print(f"yalnız {tool}: {' '.join(call)}")
    same = left == right
    print(f"{'aynı' if same else 'FARKLI'}: program {len(left[0])} gölgelendirici, "
          f"{len(left[1])} çağrı; RenderDoc {len(right[0])} gölgelendirici, {len(right[1])} çağrı")
    return 0 if same else 3


sys.exit(main())
