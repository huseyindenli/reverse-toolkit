/* Penceresiz küçük OpenGL örneği (examples/renderdoc-ornegi.sh derler).
   16x16'lık bir dokuyu temizler, sol yarısına bir dikdörtgen çizer.  Kare içinde
   yaptığı her çağrıyı kendisi de yazar; RenderDoc'un kaydı bununla karşılaştırılır.
   Satırlar: "SHADER tür=değer kaynak-onaltılık", "CAGRI ad argüman=değer...", "PIKSEL x y rgba",
   sonda "SON".  RenderDoc altında değilse yakalama yapmadan aynı işi yapar. */
#define _GNU_SOURCE
#define GL_GLEXT_PROTOTYPES
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GL/gl.h>
#include <GL/glext.h>
#include <dlfcn.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include "renderdoc_app.h"

static const char *VS =
  "#version 330 core\n"
  "void main() {\n"
  "  vec2 p = vec2(gl_VertexID & 1, gl_VertexID >> 1);\n"
  "  gl_Position = vec4(p.x - 1.0, p.y * 2.0 - 1.0, 0.0, 1.0);\n"
  "}\n";
static const char *FS =
  "#version 330 core\n"
  "out vec4 renk;\n"
  "void main() { renk = vec4(1.0, 0.0, 0.0, 1.0); }\n";

static void dur(const char *neden) { fprintf(stderr, "%s\n", neden); exit(1); }

static GLuint shader(GLenum tur, const char *ad, const char *kaynak) {
  GLint oldu;
  GLuint s = glCreateShader(tur);
  glShaderSource(s, 1, &kaynak, NULL);
  glCompileShader(s);
  glGetShaderiv(s, GL_COMPILE_STATUS, &oldu);
  if (!oldu) dur("golgelendirici derlenemedi");
  printf("SHADER %s=%u ", ad, tur);
  for (const char *c = kaynak; *c; c++) printf("%02x", (unsigned char)*c);
  printf("\n");
  return s;
}

static void piksel(int x, int y) {
  unsigned char p[4];
  glReadPixels(x, y, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, p);
  printf("PIKSEL %d %d %02x%02x%02x%02x\n", x, y, p[0], p[1], p[2], p[3]);
}

int main(void) {
  RENDERDOC_API_1_1_2 *rd = NULL;
  void *kitap = dlopen("librenderdoc.so", RTLD_NOW | RTLD_NOLOAD);
  if (kitap) {
    pRENDERDOC_GetAPI al = (pRENDERDOC_GetAPI)dlsym(kitap, "RENDERDOC_GetAPI");
    if (!al || al(eRENDERDOC_API_Version_1_1_2, (void **)&rd) != 1) dur("RenderDoc arayuzu yok");
    rd->SetCaptureFilePathTemplate("kare");
  }

  EGLDisplay ekran = eglGetPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, NULL);
  if (!eglInitialize(ekran, NULL, NULL) || !eglBindAPI(EGL_OPENGL_API)) dur("EGL baslatilamadi");
  EGLint istek[] = {EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_RENDERABLE_TYPE, EGL_OPENGL_BIT, EGL_NONE};
  EGLint surum[] = {EGL_CONTEXT_MAJOR_VERSION, 3, EGL_CONTEXT_MINOR_VERSION, 3,
                    EGL_CONTEXT_OPENGL_PROFILE_MASK, EGL_CONTEXT_OPENGL_CORE_PROFILE_BIT, EGL_NONE};
  EGLConfig ayar;
  EGLint sayi = 0;
  if (!eglChooseConfig(ekran, istek, &ayar, 1, &sayi) || sayi != 1) dur("EGL ayari yok");
  EGLContext baglam = eglCreateContext(ekran, ayar, EGL_NO_CONTEXT, surum);
  if (!eglMakeCurrent(ekran, EGL_NO_SURFACE, EGL_NO_SURFACE, baglam)) dur("OpenGL 3.3 yok");

  GLuint doku, hedef, dizi, prog = glCreateProgram();
  GLint oldu;
  glGenTextures(1, &doku);
  glBindTexture(GL_TEXTURE_2D, doku);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, 16, 16, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
  glGenFramebuffers(1, &hedef);
  glBindFramebuffer(GL_FRAMEBUFFER, hedef);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, doku, 0);
  glGenVertexArrays(1, &dizi);
  glBindVertexArray(dizi);
  glAttachShader(prog, shader(GL_VERTEX_SHADER, "GL_VERTEX_SHADER", VS));
  glAttachShader(prog, shader(GL_FRAGMENT_SHADER, "GL_FRAGMENT_SHADER", FS));
  glLinkProgram(prog);
  glGetProgramiv(prog, GL_LINK_STATUS, &oldu);
  if (!oldu) dur("program baglanamadi");
  glUseProgram(prog);

  if (rd) rd->StartFrameCapture(NULL, NULL);
  glViewport(0, 0, 16, 16);
  printf("CAGRI glViewport x=0 y=0 width=16 height=16\n");
  glClearColor(0.25f, 0.5f, 0.75f, 1.0f);
  printf("CAGRI glClearColor red=0.25 green=0.5 blue=0.75 alpha=1\n");
  glClear(GL_COLOR_BUFFER_BIT);
  printf("CAGRI glClear mask=GL_COLOR_BUFFER_BIT=%u\n", GL_COLOR_BUFFER_BIT);
  glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
  printf("CAGRI glDrawArrays mode=GL_TRIANGLE_STRIP=%u first=0 count=4\n", GL_TRIANGLE_STRIP);
  if (glGetError() != GL_NO_ERROR) dur("OpenGL hatasi");
  if (rd && rd->EndFrameCapture(NULL, NULL) != 1) dur("yakalama bitirilemedi");

  piksel(3, 8);
  piksel(12, 8);
  printf("SON\n");
  return 0;
}
