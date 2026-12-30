// Copyright (C) 2026 Germán Luis Aracil Boned <garacilb@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later
#include <jansson.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char *page(int first) {
    json_t *rows = json_array();
    for (int id = first; id < first + 64; ++id) {
        json_t *row = json_object();
        const char *body = (id & 7) ? "received" : "new \"message\"";
        if (json_object_set_new(row, "body", json_string(body)) ||
            json_object_set_new(row, "id", json_integer(id)) ||
            json_object_set_new(row, "sender", json_string("test@example.org")) ||
            json_object_set_new(row, "size", json_integer(64 + (id & 255))) ||
            json_object_set_new(row, "time", json_integer(1700000000 + id)) ||
            json_array_append_new(rows, row))
            exit(1);
    }
    char *text = json_dumps(rows, JSON_COMPACT);
    json_decref(rows);
    if (!text) exit(1);
    return text;
}

int main(int argc, char **argv) {
    (void)argv;
    int count = argc > 1 ? 32 : 4096;
    size_t total = 0;
    for (int i = 0; i < count; ++i) {
        char *text = page((i & 31) * 64);
        size_t length = strlen(text);
        if (count == 32) puts(text);
        if ((size_t)i >= length) return 1;
        total += length + (unsigned char)text[i];
        free(text);
    }
    printf("%zu\n", total);
    return 0;
}
