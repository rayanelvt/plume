"""Ce qui, dans cette version de LibreOffice, ne se compile plus pour iPad. Rien d’autre n’est touché."""
def change(f, avant, apres):
    s = open(f, encoding="utf-8").read()
    if apres in s and (avant in apres or avant not in s): return
    assert s.count(avant) == 1, f
    open(f, "w", encoding="utf-8").write(s.replace(avant, apres)); print("recette adaptée :", f)
# Le hasard vient d'Apple (arc4random), pas d'un appel propre à Linux.
a = "else ifneq ($(filter EMSCRIPTEN MACOSX,$(OS)),)\n"
change("external/expat/StaticLibrary_expat.mk", a, """else ifeq ($(OS),iOS)
$(eval $(call gb_StaticLibrary_add_defs,expat,\\
	-DHAVE_ARC4RANDOM_BUF \\
))
$(eval $(call gb_StaticLibrary_add_generated_cobjects,expat,\\
	UnpackedTarball/expat/lib/random_arc4random_buf \\
))
""" + a)
# Pas d'OpenSSL dans la version iPad : curl est fait sans connexion chiffrée.
change("external/curl/ExternalProject_curl.mk", "$(if $(filter iOS MACOSX,$(OS)),--with-apple-sectrust)", "$(if $(filter MACOSX,$(OS)),--with-apple-sectrust) $(if $(filter iOS,$(OS)),--without-ssl)")
# L'affichage iPad n'a pas suivi les derniers changements de LibreOffice : on le remet d'accord avec le reste.
# Sur Mac le dessin passe par Skia ; sur iPad il reste fait directement par Apple (Quartz).
g = "vcl/quartz/salgdi.cxx"
change(g, "#if !HAVE_FEATURE_SKIA\n", "#if !HAVE_FEATURE_SKIA && !defined IOS\n")
change(g, "#include <skia/osx/gdiimpl.hxx>\n", "#ifdef IOS\n#include <algorithm>\n#include <comphelper/scopeguard.hxx>\n#else\n#include <skia/osx/gdiimpl.hxx>\n#endif\n")
change(g, "    if(bPrinter)\n        mpBackend.reset(new AquaGraphicsBackend(maShared));\n    else\n",
    "#ifdef IOS\n    (void)bPrinter;\n    mpBackend.reset(new AquaGraphicsBackend(maShared));\n#else\n    if(bPrinter)\n        mpBackend.reset(new AquaGraphicsBackend(maShared));\n    else\n")
change(g, "        mpBackend.reset(new AquaSkiaSalGraphicsImpl(*this, maShared));\n    }\n", "        mpBackend.reset(new AquaSkiaSalGraphicsImpl(*this, maShared));\n    }\n#endif\n")
change("vcl/inc/quartz/salgdi.h", "class AquaSalFrame;\nclass XorEmulation;", "class AquaSalFrame;\nclass SalVirtualDevice;\nclass XorEmulation;")
change("vcl/quartz/salvd.cxx", "pNew->SetSize( nDX, nDY );", "pNew->SetSize( nDX, nDY, bAlphaMaskTransparent );")
i = "vcl/ios/salios.cxx"
change(i, "AquaSalVirtualDevice::SetSize( tools::Long nDX, tools::Long nDY )", "AquaSalVirtualDevice::SetSize( tools::Long nDX, tools::Long nDY, bool /*bAlphaMaskTransparent*/ )")
change(i, "pSrcGraphics->GetImpl()->getBitmap(rPosAry.mnSrcX, rPosAry.mnSrcY, rPosAry.mnSrcWidth, rPosAry.mnSrcHeight)", "pSrcGraphics->GetImpl()->getBitmap(rPosAry.mnSrcX, rPosAry.mnSrcY, rPosAry.mnSrcWidth, rPosAry.mnSrcHeight, false)")
change(i, "pBitmap = getBitmap(rPosAry.mnSrcX, rPosAry.mnSrcY, rPosAry.mnSrcWidth, rPosAry.mnSrcHeight)", "pBitmap = getBitmap(rPosAry.mnSrcX, rPosAry.mnSrcY, rPosAry.mnSrcWidth, rPosAry.mnSrcHeight, false)")
change("vcl/ios/iosinst.cxx", "[CreateNSString(rMessage) autorelease]);\n\n    return 0;\n", "[CreateNSString(rMessage) autorelease]);\n")
change("desktop/source/lib/init.cxx", "pWindow->PaintToDevice(pDevice.get(), Point(0, 0));", "pWindow->PaintToDevice(*pDevice, Point(0, 0));")
