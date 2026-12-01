/* Expose a libyaml document as data while retaining scalar tags and styles.
   With --graph, preserve exact event tags and scalar plain_implicit flags
   across scalars, sequences, and mappings. Applications apply their own
   scalar resolution and schema. */
#include <limits.h>
#include <stdbool.h>
#include <stdint.h>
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

static void nullable_cstr(const char *text) {
    if (!text) {
        fputs("null", stdout);
        return;
    }
    string((const unsigned char *)text, strlen(text));
}

static char *dup_bytes_cstr(const unsigned char *text) {
    if (!text) {
        return NULL;
    }
    size_t len = strlen((const char *)text);
    char *copy = (char *)malloc(len + 1);
    if (!copy) {
        return NULL;
    }
    memcpy(copy, text, len + 1);
    return copy;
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

typedef enum {
    GRAPH_SCALAR = 1,
    GRAPH_SEQUENCE = 2,
    GRAPH_MAPPING = 3
} graph_kind_t;

typedef struct {
    int key;
    int value;
} graph_pair_t;

typedef struct {
    graph_kind_t kind;
    int style;
    bool plain_implicit;
    char *tag;
    unsigned char *value;
    size_t length;
    int *items;
    size_t item_count;
    size_t item_cap;
    graph_pair_t *pairs;
    size_t pair_count;
    size_t pair_cap;
} graph_node_t;

typedef struct {
    char *name;
    int node_id;
} graph_anchor_t;

typedef struct {
    graph_node_t *nodes;
    size_t node_count;
    size_t node_cap;
    graph_anchor_t *anchors;
    size_t anchor_count;
    size_t anchor_cap;
} graph_t;

typedef struct {
    int node_id;
    bool is_mapping;
    bool has_pending_key;
    int pending_key;
} graph_frame_t;

static void graph_free(graph_t *graph) {
    for (size_t i = 0; i < graph->node_count; i++) {
        free(graph->nodes[i].tag);
        free(graph->nodes[i].value);
        free(graph->nodes[i].items);
        free(graph->nodes[i].pairs);
    }
    free(graph->nodes);
    for (size_t i = 0; i < graph->anchor_count; i++) {
        free(graph->anchors[i].name);
    }
    free(graph->anchors);
    memset(graph, 0, sizeof(*graph));
}

static bool grow_buffer(void **ptr, size_t *cap, size_t needed, size_t elem_size) {
    if (needed <= *cap) {
        return true;
    }
    size_t next = *cap ? *cap : 16;
    while (next < needed) {
        if (next > SIZE_MAX / 2) {
            return false;
        }
        next *= 2;
    }
    if (next > SIZE_MAX / elem_size) {
        return false;
    }
    void *grown = realloc(*ptr, next * elem_size);
    if (!grown) {
        return false;
    }
    *ptr = grown;
    *cap = next;
    return true;
}

static int graph_add_node(graph_t *graph, graph_kind_t kind, const yaml_char_t *tag) {
    if (graph->node_count >= (size_t)INT_MAX) {
        return 0;
    }
    if (!grow_buffer((void **)&graph->nodes, &graph->node_cap, graph->node_count + 1, sizeof(graph_node_t))) {
        return 0;
    }
    graph_node_t *node = &graph->nodes[graph->node_count];
    memset(node, 0, sizeof(*node));
    node->kind = kind;
    if (tag) {
        node->tag = dup_bytes_cstr(tag);
        if (!node->tag) {
            return 0;
        }
    }
    graph->node_count++;
    return (int)graph->node_count;
}

static bool graph_register_anchor(graph_t *graph, const yaml_char_t *anchor, int node_id) {
    if (!anchor) {
        return true;
    }
    const char *name = (const char *)anchor;
    for (size_t i = 0; i < graph->anchor_count; i++) {
        if (strcmp(graph->anchors[i].name, name) == 0) {
            fprintf(stderr, "duplicate anchor: %s\n", name);
            return false;
        }
    }
    if (!grow_buffer((void **)&graph->anchors, &graph->anchor_cap, graph->anchor_count + 1, sizeof(graph_anchor_t))) {
        fputs("out of memory\n", stderr);
        return false;
    }
    char *copy = dup_bytes_cstr(anchor);
    if (!copy) {
        fputs("out of memory\n", stderr);
        return false;
    }
    graph->anchors[graph->anchor_count].name = copy;
    graph->anchors[graph->anchor_count].node_id = node_id;
    graph->anchor_count++;
    return true;
}

static int graph_lookup_anchor(const graph_t *graph, const yaml_char_t *anchor) {
    const char *name = (const char *)anchor;
    for (size_t i = 0; i < graph->anchor_count; i++) {
        if (strcmp(graph->anchors[i].name, name) == 0) {
            return graph->anchors[i].node_id;
        }
    }
    return 0;
}

static bool graph_attach_child(graph_t *graph, graph_frame_t *frames, size_t frame_count,
                               int *root_id, int child_id) {
    if (frame_count == 0) {
        if (*root_id != 0) {
            fputs("unexpected extra root YAML node\n", stderr);
            return false;
        }
        *root_id = child_id;
        return true;
    }
    graph_frame_t *frame = &frames[frame_count - 1];
    graph_node_t *parent = &graph->nodes[frame->node_id - 1];
    if (!frame->is_mapping) {
        if (!grow_buffer((void **)&parent->items, &parent->item_cap, parent->item_count + 1, sizeof(int))) {
            fputs("out of memory\n", stderr);
            return false;
        }
        parent->items[parent->item_count++] = child_id;
        return true;
    }
    if (!frame->has_pending_key) {
        frame->pending_key = child_id;
        frame->has_pending_key = true;
        return true;
    }
    if (!grow_buffer((void **)&parent->pairs, &parent->pair_cap, parent->pair_count + 1, sizeof(graph_pair_t))) {
        fputs("out of memory\n", stderr);
        return false;
    }
    parent->pairs[parent->pair_count].key = frame->pending_key;
    parent->pairs[parent->pair_count].value = child_id;
    parent->pair_count++;
    frame->has_pending_key = false;
    frame->pending_key = 0;
    return true;
}

static bool parse_graph_document(yaml_parser_t *parser, graph_t *graph, int *root_id) {
    graph_frame_t *frames = NULL;
    size_t frame_count = 0;
    size_t frame_cap = 0;
    bool ok = false;
    bool done = false;

    while (!done) {
        yaml_event_t event;
        if (!yaml_parser_parse(parser, &event)) {
            goto cleanup;
        }
        switch (event.type) {
            case YAML_DOCUMENT_END_EVENT:
                if (frame_count != 0 || *root_id == 0) {
                    fputs("incomplete YAML document\n", stderr);
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                done = true;
                break;

            case YAML_ALIAS_EVENT: {
                int target = graph_lookup_anchor(graph, event.data.alias.anchor);
                if (target == 0) {
                    fprintf(stderr, "undefined alias: %s\n", (const char *)event.data.alias.anchor);
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                if (!graph_attach_child(graph, frames, frame_count, root_id, target)) {
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                break;
            }

            case YAML_SCALAR_EVENT: {
                int id = graph_add_node(graph, GRAPH_SCALAR, event.data.scalar.tag);
                if (id == 0) {
                    fputs("out of memory\n", stderr);
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                graph_node_t *node = &graph->nodes[id - 1];
                node->style = (int)event.data.scalar.style;
                node->plain_implicit = event.data.scalar.plain_implicit != 0;
                node->length = event.data.scalar.length;
                if (node->length > 0) {
                    node->value = (unsigned char *)malloc(node->length);
                    if (!node->value) {
                        fputs("out of memory\n", stderr);
                        yaml_event_delete(&event);
                        goto cleanup;
                    }
                    memcpy(node->value, event.data.scalar.value, node->length);
                }
                if (!graph_register_anchor(graph, event.data.scalar.anchor, id) ||
                    !graph_attach_child(graph, frames, frame_count, root_id, id)) {
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                break;
            }

            case YAML_SEQUENCE_START_EVENT: {
                int id = graph_add_node(graph, GRAPH_SEQUENCE, event.data.sequence_start.tag);
                if (id == 0) {
                    fputs("out of memory\n", stderr);
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                if (!graph_register_anchor(graph, event.data.sequence_start.anchor, id) ||
                    !graph_attach_child(graph, frames, frame_count, root_id, id)) {
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                if (!grow_buffer((void **)&frames, &frame_cap, frame_count + 1, sizeof(graph_frame_t))) {
                    fputs("out of memory\n", stderr);
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                frames[frame_count].node_id = id;
                frames[frame_count].is_mapping = false;
                frames[frame_count].has_pending_key = false;
                frames[frame_count].pending_key = 0;
                frame_count++;
                break;
            }

            case YAML_SEQUENCE_END_EVENT:
                if (frame_count == 0 || frames[frame_count - 1].is_mapping) {
                    fputs("unexpected sequence end event\n", stderr);
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                frame_count--;
                break;

            case YAML_MAPPING_START_EVENT: {
                int id = graph_add_node(graph, GRAPH_MAPPING, event.data.mapping_start.tag);
                if (id == 0) {
                    fputs("out of memory\n", stderr);
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                if (!graph_register_anchor(graph, event.data.mapping_start.anchor, id) ||
                    !graph_attach_child(graph, frames, frame_count, root_id, id)) {
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                if (!grow_buffer((void **)&frames, &frame_cap, frame_count + 1, sizeof(graph_frame_t))) {
                    fputs("out of memory\n", stderr);
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                frames[frame_count].node_id = id;
                frames[frame_count].is_mapping = true;
                frames[frame_count].has_pending_key = false;
                frames[frame_count].pending_key = 0;
                frame_count++;
                break;
            }

            case YAML_MAPPING_END_EVENT:
                if (frame_count == 0 || !frames[frame_count - 1].is_mapping ||
                    frames[frame_count - 1].has_pending_key) {
                    fputs("unexpected mapping end event\n", stderr);
                    yaml_event_delete(&event);
                    goto cleanup;
                }
                frame_count--;
                break;

            default:
                fputs("unexpected YAML event in document\n", stderr);
                yaml_event_delete(&event);
                goto cleanup;
        }
        yaml_event_delete(&event);
    }
    ok = true;

cleanup:
    free(frames);
    return ok;
}

static bool parse_single_graph(yaml_parser_t *parser, graph_t *graph, int *root_id) {
    yaml_event_t event;
    if (!yaml_parser_parse(parser, &event)) {
        return false;
    }
    if (event.type != YAML_STREAM_START_EVENT) {
        yaml_event_delete(&event);
        fputs("expected YAML stream start\n", stderr);
        return false;
    }
    yaml_event_delete(&event);

    if (!yaml_parser_parse(parser, &event)) {
        return false;
    }
    if (event.type == YAML_STREAM_END_EVENT) {
        yaml_event_delete(&event);
        *root_id = 0;
        return true;
    }
    if (event.type != YAML_DOCUMENT_START_EVENT) {
        yaml_event_delete(&event);
        fputs("expected YAML document start\n", stderr);
        return false;
    }
    yaml_event_delete(&event);

    if (!parse_graph_document(parser, graph, root_id)) {
        return false;
    }

    if (!yaml_parser_parse(parser, &event)) {
        return false;
    }
    yaml_event_type_t trailing = event.type;
    yaml_event_delete(&event);
    if (trailing == YAML_STREAM_END_EVENT) {
        return true;
    }
    fputs("more than one YAML document\n", stderr);
    return false;
}

static bool emit_graph_node(const graph_node_t *node) {
    if (node->kind == GRAPH_SCALAR) {
        printf("[\"scalar\",%d,", node->style);
        nullable_cstr(node->tag);
        printf(",%s,", node->plain_implicit ? "true" : "false");
        string(node->value ? node->value : (const unsigned char *)"", node->length);
        putchar(']');
    } else if (node->kind == GRAPH_SEQUENCE) {
        fputs("[\"sequence\",", stdout);
        nullable_cstr(node->tag);
        fputs(",[", stdout);
        for (size_t i = 0; i < node->item_count; i++) {
            if (i > 0) {
                putchar(',');
            }
            printf("%d", node->items[i]);
        }
        fputs("]]", stdout);
    } else if (node->kind == GRAPH_MAPPING) {
        fputs("[\"mapping\",", stdout);
        nullable_cstr(node->tag);
        fputs(",[", stdout);
        for (size_t i = 0; i < node->pair_count; i++) {
            if (i > 0) {
                putchar(',');
            }
            printf("[%d,%d]", node->pairs[i].key, node->pairs[i].value);
        }
        fputs("]]", stdout);
    } else {
        return false;
    }
    return true;
}

static int run_graph(const char *path) {
    FILE *input = fopen(path, "rb");
    if (!input) {
        perror(path);
        return 1;
    }
    yaml_parser_t parser;
    if (!yaml_parser_initialize(&parser)) {
        fclose(input);
        fputs("cannot initialize YAML parser\n", stderr);
        return 1;
    }
    yaml_parser_set_input_file(&parser, input);
    graph_t graph;
    memset(&graph, 0, sizeof(graph));
    int root_id = 0;
    bool parsed = parse_single_graph(&parser, &graph, &root_id);
    if (!parsed && parser.problem) {
        fprintf(stderr, "%s:%zu:%zu: %s\n", path, parser.problem_mark.line + 1,
                parser.problem_mark.column + 1, parser.problem);
    }
    yaml_parser_delete(&parser);
    fclose(input);
    if (!parsed) {
        graph_free(&graph);
        return 1;
    }
    bool ok = true;
    if (root_id > 0) {
        printf("[%d,[", root_id);
        for (size_t i = 0; i < graph.node_count; i++) {
            if (i > 0) {
                putchar(',');
            }
            if (!emit_graph_node(&graph.nodes[i])) {
                ok = false;
                break;
            }
        }
        fputs("]]", stdout);
    } else {
        fputs("null", stdout);
    }
    graph_free(&graph);
    if (!ok) {
        fputs("cannot serialize YAML document graph\n", stderr);
        return 1;
    }
    putchar('\n');
    return fflush(stdout) == 0 ? 0 : 1;
}

int main(int argc, char **argv) {
    if (argc == 3 && strcmp(argv[1], "--graph") == 0) {
        return run_graph(argv[2]);
    }
    if (argc != 2 || strcmp(argv[1], "--graph") == 0) {
        fputs("usage: yaml-ast [--graph] FILE\n", stderr);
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
