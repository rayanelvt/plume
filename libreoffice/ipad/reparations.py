"""Deux bibliothèques fournies avec LibreOffice ne se compilent plus pour iPad dans cette version. Seule leur recette change."""
def change(f, avant, apres):
    s = open(f, encoding="utf-8").read()
    if apres in s: return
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
