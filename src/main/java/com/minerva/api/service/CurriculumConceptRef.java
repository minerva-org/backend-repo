package com.minerva.api.service;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

import tools.jackson.databind.JsonNode;

/** Concepto del árbol enviado por el editor; el id puede ser temporal (TEMP-...). */
record CurriculumConceptRef(String id, String nombre, String ruta) {

    static List<CurriculumConceptRef> collect(JsonNode tree) {
        List<CurriculumConceptRef> concepts = new ArrayList<>();
        walk(tree, List.of(), true, concepts);
        return List.copyOf(concepts);
    }

    private static void walk(
            JsonNode node,
            List<String> ancestors,
            boolean root,
            List<CurriculumConceptRef> concepts) {
        if (node == null || !node.isObject()) {
            return;
        }
        String id = text(node, "id");
        String name = text(node, "nombre");
        String type = text(node, "tipo").toLowerCase(Locale.ROOT);
        List<String> path = ancestors;
        if (!root && !name.isBlank()) {
            path = new ArrayList<>(ancestors);
            path.add(label(type) + ": " + name);
        }
        if ("concepto".equals(type) && !id.isBlank() && !name.isBlank()) {
            concepts.add(new CurriculumConceptRef(
                    id, name, String.join(" / ", path)));
        }
        JsonNode children = node.get("hijos");
        if (children != null && children.isArray()) {
            for (JsonNode child : children) {
                walk(child, path, false, concepts);
            }
        }
    }

    private static String label(String type) {
        return type.isBlank()
                ? "Nodo"
                : Character.toUpperCase(type.charAt(0)) + type.substring(1);
    }

    private static String text(JsonNode node, String field) {
        JsonNode value = node.get(field);
        return value != null && value.isString() ? value.asString().trim() : "";
    }
}
