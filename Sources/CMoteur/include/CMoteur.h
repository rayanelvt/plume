/* Pont C entre Plume et LibreOfficeKit.
 * This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/. */
#ifndef CMOTEUR_H
#define CMOTEUR_H
#include <stdbool.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void (*mt_callback)(int type, const char *payload, void *ctx);

/* Toutes les coordonnées sont en twips (1/1440 de pouce).
 * Les char* renvoyés se libèrent avec mt_free. */
void *mt_office_init(const char *program_dir, const char *profile_url);
char *mt_office_error(void *office);
char *mt_office_version(void *office);
void mt_free(void *office, char *s);

void *mt_doc_load(void *office, const char *url, const char *options);
void mt_doc_close(void *doc);
bool mt_doc_save(void *doc, const char *url, const char *format, const char *options);
int mt_doc_type(void *doc); /* 0 texte, 1 classeur, 2 présentation, 3 dessin */
void mt_doc_prepare(void *doc, const char *args_json);
void mt_doc_callback(void *doc, mt_callback cb, void *ctx);
void mt_doc_size(void *doc, long *w, long *h);
char *mt_doc_page_rects(void *doc);

int mt_doc_parts(void *doc);
int mt_doc_part(void *doc);
void mt_doc_set_part(void *doc, int part);
char *mt_doc_part_name(void *doc, int part);

/* Pixels BGRA (ou RGBA, voir mt_doc_is_bgra) prémultipliés, 4*pw*ph octets. */
void mt_doc_paint(void *doc, unsigned char *buf, int pw, int ph, int x, int y, int w, int h);
bool mt_doc_is_bgra(void *doc);
void mt_doc_visible_area(void *doc, int x, int y, int w, int h);

void mt_doc_key(void *doc, bool down, int char_code, int key_code);
/* kind : 0 appui, 1 relâchement, 2 déplacement */
void mt_doc_mouse(void *doc, int kind, int x, int y, int count, int buttons, int modifiers);
void mt_doc_command(void *doc, const char *uno, const char *args_json);
char *mt_doc_command_values(void *doc, const char *uno);
char *mt_doc_selection(void *doc, const char *mime);
bool mt_doc_paste(void *doc, const char *mime, const char *data, size_t n);

#ifdef __cplusplus
}
#endif
#endif
