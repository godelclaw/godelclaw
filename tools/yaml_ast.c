/* Expose a libyaml document as data while retaining scalar tags and styles.
   Applications apply their own scalar resolution and schema. */
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <yaml.h>

static void string(const unsigned char *text, size_t length) {
    putchar('"');
    for (size_t index = 0; index < length; index++) {
        unsigned char byte = text[index];
        if (byte == '"' || byte == '\\') {
            putchar('\\');
            putchar(byte);
        } else if (byte < 0x20) {
            printf("\\u%04x", byte);
        } else {
            putchar(byte);
        }
    }
    putchar('"');
}

static bool value(const yaml_node_t *node) {
    if (node->type == YAML_SCALAR_NODE) {
        printf("[\"scalar\",%d,", node->data.scalar.style);
        string(node->tag, strlen((const char *)node->tag));
        putchar(',');
        string(node->data.scalar.value, node->data.scalar.length);
        putchar(']');
    } else if (node->type == YAML_SEQUENCE_NODE) {
        fputs("[\"sequence\",[", stdout);
        for (yaml_node_item_t *item = node->data.sequence.items.start;
             item != node->data.sequence.items.top; item++) {
            if (item != node->data.sequence.items.start) {
                putchar(',');
            }
            printf("%d", *item);
        }
        fputs("]]", stdout);
    } else if (node->type == YAML_MAPPING_NODE) {
        fputs("[\"mapping\",[", stdout);
        for (yaml_node_pair_t *pair = node->data.mapping.pairs.start;
             pair != node->data.mapping.pairs.top; pair++) {
            if (pair != node->data.mapping.pairs.start) {
                putchar(',');
            }
            printf("[%d,%d]", pair->key, pair->value);
        }
        fputs("]]", stdout);
    } else {
        return false;
    }
    return true;
}

static bool single_document(yaml_parser_t *parser, yaml_document_t *document) {
    if (!yaml_parser_load(parser, document)) {
        return false;
    }
    yaml_document_t trailing;
    if (!yaml_parser_load(parser, &trailing)) {
        yaml_document_delete(document);
        return false;
    }
    bool end = yaml_document_get_root_node(&trailing) == NULL;
    yaml_document_delete(&trailing);
    if (!end) {
        yaml_document_delete(document);
        fputs("more than one YAML document\n", stderr);
    }
    return end;
}

int main(int argc, char **argv) {
    if (argc != 2) {
        fputs("usage: yaml-ast FILE\n", stderr);
        return 2;
    }
    FILE *input = fopen(argv[1], "rb");
    if (!input) {
        perror(argv[1]);
        return 1;
    }
    yaml_parser_t parser;
    if (!yaml_parser_initialize(&parser)) {
        fclose(input);
        fputs("cannot initialize YAML parser\n", stderr);
        return 1;
    }
    yaml_parser_set_input_file(&parser, input);
    yaml_document_t document;
    bool parsed = single_document(&parser, &document);
    if (!parsed && parser.problem) {
        fprintf(stderr, "%s:%zu:%zu: %s\n", argv[1], parser.problem_mark.line + 1,
                parser.problem_mark.column + 1, parser.problem);
    }
    yaml_parser_delete(&parser);
    fclose(input);
    if (!parsed) {
        return 1;
    }
    yaml_node_t *root = yaml_document_get_root_node(&document);
    bool ok = true;
    if (root) {
        /* Aliases retain their node IDs, including back edges. */
        fputs("[1,[", stdout);
        for (const yaml_node_t *node = document.nodes.start; node != document.nodes.top; node++) {
            if (node != document.nodes.start) {
                putchar(',');
            }
            if (!value(node)) {
                ok = false;
                break;
            }
        }
        fputs("]]", stdout);
    } else {
        fputs("null", stdout);
    }
    yaml_document_delete(&document);
    if (!ok) {
        fputs("cannot serialize YAML document tree\n", stderr);
        return 1;
    }
    putchar('\n');
    return fflush(stdout) == 0 ? 0 : 1;
}
