/* Essai de bout en bout du moteur : saisie, mise en forme, rendu, enregistrement. */
#include "CMoteur.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
static int trouve, bavard, inval, curseur, gras, echecs;
static void cb(int t, const char *p, void *c)
{
    (void)c;
    if (bavard) printf("  [%d] %.150s\n", t, p ? p : "");
    if (t == 0) inval++;
    if (t == 1) curseur++;
    if (t == 15) trouve++;
    if (t == 8 && p && !strcmp(p, ".uno:Bold=true")) gras++;
}
static void verifie(const char *nom, int ok) { printf("%s %s\n", ok ? "OK   " : "ÉCHEC", nom); if (!ok) echecs++; }
static void tape(void *d, const char *s) { for (; *s; s++) { mt_doc_key(d, 1, *s, 0); mt_doc_key(d, 0, *s, 0); } }
int main(int n, char **v)
{
    if (n < 3) { fprintf(stderr, "essai <dossier programme> <dossier de sortie>\n"); return 2; }
    bavard = getenv("BAVARD") != NULL;
    char b[2048];
    snprintf(b, sizeof b, "file://%s/profil", v[2]);
    void *o = mt_office_init(v[1], b);
    verifie("démarrage du moteur", o != NULL);
    if (!o) return 1;
    char *s = mt_office_version(o); printf("      %s\n", s); mt_free(o, s);
    void *d = mt_doc_load(o, "private:factory/swriter", "Language=fr-FR");
    verifie("nouveau document", d != NULL);
    if (!d) { printf("%s\n", mt_office_error(o)); return 1; }
    mt_doc_prepare(d, NULL);
    mt_doc_callback(d, cb, NULL);
    sleep(1);
    /* Depuis la 26.8, le moteur ne signale que ce qui a déjà été dessiné. */
    static unsigned char tuile[256 * 256 * 4];
    mt_doc_visible_area(d, 0, 0, 12000, 12000);
    mt_doc_paint(d, tuile, 256, 256, 0, 0, 6000, 6000);
    inval = 0;
    mt_doc_command(d, ".uno:StyleApply", "{\"Style\":{\"type\":\"string\",\"value\":\"Heading 1\"},\"FamilyName\":{\"type\":\"string\",\"value\":\"ParagraphStyles\"}}");
    tape(d, "Bonjour Plume");
    mt_doc_key(d, 1, 13, 1280); mt_doc_key(d, 0, 13, 1280);
    mt_doc_command(d, ".uno:Bold", NULL);
    tape(d, "Texte en gras.");
    const char *u = " Été à Noël 🎄"; mt_doc_paste(d, "text/plain;charset=utf-8", u, strlen(u));
    sleep(2);
    verifie("invalidations de tuiles reçues", inval > 0);
    verifie("curseur reçu", curseur > 0);
    verifie("état gras reçu", gras > 0);
    mt_doc_command(d, ".uno:SelectAll", NULL); sleep(1);
    s = mt_doc_selection(d, "text/plain;charset=utf-8");
    printf("      « %s »\n", s ? s : "");
    verifie("texte relu à l'identique", s && strstr(s, "Bonjour Plume") && strstr(s, "Texte en gras. Été à Noël 🎄")); mt_free(o, s);
    mt_doc_command(d, ".uno:ExecuteSearch", "{\"SearchItem.SearchString\":{\"type\":\"string\",\"value\":\"gras\"},\"SearchItem.Backward\":{\"type\":\"boolean\",\"value\":\"false\"},\"SearchItem.Command\":{\"type\":\"long\",\"value\":\"0\"}}");
    sleep(1); verifie("recherche", trouve > 0);
    s = mt_doc_command_values(d, ".uno:StyleApply"); verifie("liste des styles", s && strstr(s, "Heading 1"));
    if (bavard && s) printf("%.1500s\n", s);
    mt_free(o, s);
    s = mt_doc_page_rects(d); printf("      pages %s\n", s); mt_free(o, s);
    long w, h; mt_doc_size(d, &w, &h); verifie("taille du document", w > 10000 && h > 10000);
    int pw = 800, ph = (int)(800 * h / w); unsigned char *px = calloc(4, (size_t)pw * ph);
    mt_doc_paint(d, px, pw, ph, 0, 0, (int)w, (int)h);
    int bg = mt_doc_is_bgra(d); long sombre = 0;
    snprintf(b, sizeof b, "%s/page.ppm", v[2]); FILE *f = fopen(b, "wb"); fprintf(f, "P6 %d %d 255\n", pw, ph);
    for (long i = 0; i < (long)pw * ph; i++) { unsigned char *p = px + 4 * i, c[3] = {p[bg ? 2 : 0], p[1], p[bg ? 0 : 2]}; fwrite(c, 1, 3, f); sombre += c[0] < 80; }
    fclose(f); verifie("page dessinée", sombre > 200); printf("      %s\n", bg ? "BGRA" : "RGBA");
    snprintf(b, sizeof b, "file://%s/essai.fodt", v[2]); mt_doc_save(d, b, "fodt", NULL);
    static char xml[1 << 20]; FILE *x = fopen(b + 7, "r"); if (x) { fread(xml, 1, sizeof xml - 1, x); fclose(x); }
    s = strstr(xml, "<text:h "); verifie("style Titre 1 appliqué", s && strstr(s, "outline-level=\"1\">Bonjour Plume"));
    const char *ext[] = {"odt", "docx", "pdf"};
    for (int i = 0; i < 3; i++) {
        snprintf(b, sizeof b, "file://%s/essai.%s", v[2], ext[i]);
        verifie(ext[i], mt_doc_save(d, b, ext[i], i < 1 ? "TakeOwnership" : NULL) && access(b + 7, R_OK) == 0);
    }
    mt_doc_close(d);
    snprintf(b, sizeof b, "file://%s/essai.docx", v[2]);
    d = mt_doc_load(o, b, NULL); verifie("réouverture du .docx", d && mt_doc_type(d) == 0); if (d) mt_doc_close(d);
    /* 20 fois : taper puis coller aussitôt ne doit jamais se mélanger. */
    int ordre = 1;
    for (int i = 0; i < 20; i++) {
        d = mt_doc_load(o, "private:factory/swriter", NULL); mt_doc_prepare(d, NULL); mt_doc_callback(d, cb, NULL);
        tape(d, "abcdefghijklmnop"); mt_doc_paste(d, "text/plain;charset=utf-8", "XYZ", 3);
        snprintf(b, sizeof b, "file://%s/ordre.txt", v[2]); mt_doc_save(d, b, "txt", NULL);
        char lu[64] = {0}; FILE *t = fopen(b + 7, "r"); if (t) { fread(lu, 1, 63, t); fclose(t); }
        if (!strstr(lu, "abcdefghijklmnopXYZ")) { ordre = 0; printf("      reçu : %s\n", lu); }
        mt_doc_close(d);
    }
    verifie("ordre frappe puis collage (20 essais)", ordre);
    const char *f2[][2] = {{"private:factory/scalc", "xlsx"}, {"private:factory/simpress", "pptx"}};
    for (int i = 0; i < 2; i++) {
        d = mt_doc_load(o, f2[i][0], NULL);
        snprintf(b, sizeof b, "file://%s/essai.%s", v[2], f2[i][1]);
        if (d) { mt_doc_prepare(d, NULL); mt_doc_callback(d, cb, NULL); tape(d, "42"); mt_doc_key(d, 1, 13, 1280); s = mt_doc_part_name(d, 0); mt_doc_size(d, &w, &h); printf("      %s : %d partie(s), « %s », %ld x %ld\n", f2[i][1], mt_doc_parts(d), s, w, h); mt_free(o, s); }
        verifie(f2[i][1], d && mt_doc_type(d) == i + 1 && mt_doc_save(d, b, f2[i][1], NULL)); if (d) mt_doc_close(d);
    }
    printf("%d échec(s)\n", echecs); fflush(stdout); _exit(echecs != 0);
}
