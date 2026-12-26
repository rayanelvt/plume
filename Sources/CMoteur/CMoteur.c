/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */
#ifdef __APPLE__
#include <TargetConditionals.h>
#endif
#define LOK_USE_UNSTABLE_API
#include "LibreOfficeKit/LibreOfficeKit.h"
#include "LibreOfficeKit/LibreOfficeKitInit.h"
#include <stdlib.h>
#include "CMoteur.h"

#include <errno.h>
#include <pthread.h>
#include <time.h>

typedef struct {
    LibreOfficeKitDocument *lok;
    mt_callback cb;
    void *ctx;
    pthread_mutex_t mutex;
    pthread_cond_t cond;
    bool frappe_en_attente;
} mt_doc;

#define O(p) ((LibreOfficeKit *)(p))
#define D(p) (((mt_doc *)(p))->lok)
#define CALL(d, m, ...) (D(d)->pClass->m(D(d), ##__VA_ARGS__))

static void relais(int type, const char *payload, void *data)
{
    mt_doc *d = data;
    pthread_mutex_lock(&d->mutex);
    d->frappe_en_attente = false;
    pthread_cond_broadcast(&d->cond);
    pthread_mutex_unlock(&d->mutex);
    if (d->cb) d->cb(type, payload, d->ctx);
}

/* LibreOffice met les frappes en file d'attente mais exécute les commandes et
 * les collages tout de suite. Il n'émet ses notifications qu'une fois la file
 * vidée : on attend donc la première avant toute opération immédiate, sinon un
 * collage peut tomber au milieu du mot qu'on vient de taper. */
static void attend_frappes(void *p)
{
    mt_doc *d = p;
    struct timespec fin;
    clock_gettime(CLOCK_REALTIME, &fin);
    fin.tv_nsec += 250 * 1000000L;
    if (fin.tv_nsec >= 1000000000L) { fin.tv_sec++; fin.tv_nsec -= 1000000000L; }
    pthread_mutex_lock(&d->mutex);
    while (d->frappe_en_attente)
        if (pthread_cond_timedwait(&d->cond, &d->mutex, &fin) == ETIMEDOUT) break;
    d->frappe_en_attente = false;
    pthread_mutex_unlock(&d->mutex);
}

void *mt_office_init(const char *dir, const char *profile) { return lok_init_2(dir, profile); }
char *mt_office_error(void *o) { return O(o)->pClass->getError(O(o)); }
char *mt_office_version(void *o) { return O(o)->pClass->getVersionInfo(O(o)); }
void mt_free(void *o, char *s) { if (s) O(o)->pClass->freeError(s); }

void *mt_doc_load(void *o, const char *url, const char *opt)
{
    LibreOfficeKitDocument *lok = O(o)->pClass->documentLoadWithOptions(O(o), url, opt);
    if (!lok) return NULL;
    mt_doc *d = calloc(1, sizeof *d);
    d->lok = lok;
    pthread_mutex_init(&d->mutex, NULL);
    pthread_cond_init(&d->cond, NULL);
    return d;
}
void mt_doc_close(void *d) 
{
    CALL(d, registerCallback, NULL, NULL);
    CALL(d, destroy);
    pthread_mutex_destroy(&((mt_doc *)d)->mutex);
    pthread_cond_destroy(&((mt_doc *)d)->cond);
    free(d);
}
bool mt_doc_save(void *d, const char *url, const char *f, const char *opt)
{
    attend_frappes(d);
    return CALL(d, saveAs, url, f, opt) != 0;
}
int mt_doc_type(void *d) { return CALL(d, getDocumentType); }
void mt_doc_prepare(void *d, const char *a) { CALL(d, initializeForRendering, a); }
void mt_doc_callback(void *d, mt_callback cb, void *ctx) 
{
    ((mt_doc *)d)->cb = cb;
    ((mt_doc *)d)->ctx = ctx;
    CALL(d, registerCallback, relais, d);
}
void mt_doc_size(void *d, long *w, long *h) { CALL(d, getDocumentSize, w, h); }
char *mt_doc_page_rects(void *d) { return CALL(d, getPartPageRectangles); }

int mt_doc_parts(void *d) { return CALL(d, getParts); }
int mt_doc_part(void *d) { return CALL(d, getPart); }
void mt_doc_set_part(void *d, int p) { CALL(d, setPart, p); }
char *mt_doc_part_name(void *d, int p) { return CALL(d, getPartName, p); }

void mt_doc_paint(void *d, unsigned char *b, int pw, int ph, int x, int y, int w, int h)
{
    CALL(d, paintTile, b, pw, ph, x, y, w, h);
}
bool mt_doc_is_bgra(void *d) { return CALL(d, getTileMode) == 1; }
void mt_doc_visible_area(void *d, int x, int y, int w, int h) { CALL(d, setClientVisibleArea, x, y, w, h); }

void mt_doc_key(void *d, bool down, int c, int k)
{
    mt_doc *m = d;
    pthread_mutex_lock(&m->mutex);
    m->frappe_en_attente = true;
    pthread_mutex_unlock(&m->mutex);
    CALL(d, postKeyEvent, down ? 0 : 1, c, k);
}
void mt_doc_mouse(void *d, int kind, int x, int y, int n, int b, int m)
{
    CALL(d, postMouseEvent, kind, x, y, n, b, m);
}
void mt_doc_command(void *d, const char *u, const char *a) { attend_frappes(d); CALL(d, postUnoCommand, u, a, false); }
char *mt_doc_command_values(void *d, const char *u) { return CALL(d, getCommandValues, u); }
char *mt_doc_selection(void *d, const char *mime) { attend_frappes(d); return CALL(d, getTextSelection, mime, NULL); }
bool mt_doc_paste(void *d, const char *mime, const char *data, size_t n) { attend_frappes(d); return CALL(d, paste, mime, data, n); }
