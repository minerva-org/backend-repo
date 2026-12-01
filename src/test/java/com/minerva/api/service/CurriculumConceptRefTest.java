package com.minerva.api.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.List;

import org.junit.jupiter.api.Test;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

class CurriculumConceptRefTest {
    private final ObjectMapper mapper = new ObjectMapper();

    @Test
    void collectsConceptsWithPathAndTemporaryIds() throws Exception {
        JsonNode tree = mapper.readTree("""
                {"id":"MAT","tipo":"materia","nombre":"Software","hijos":[
                  {"id":"U1","tipo":"unidad","nombre":"Proceso","hijos":[
                    {"id":"T1","tipo":"tema","nombre":"Ágiles","hijos":[
                      {"id":"C1","tipo":"concepto","nombre":"Scrum","hijos":[]},
                      {"id":"TEMP-123","tipo":"concepto","nombre":"Kanban","hijos":[]}
                    ]}
                  ]}
                ]}
                """);

        List<CurriculumConceptRef> concepts = CurriculumConceptRef.collect(tree);

        assertEquals(2, concepts.size());
        assertEquals("C1", concepts.getFirst().id());
        assertEquals("Unidad: Proceso / Tema: Ágiles / Concepto: Scrum",
                concepts.getFirst().ruta());
        assertEquals("TEMP-123", concepts.get(1).id());
    }

    @Test
    void skipsConceptsWithoutIdOrName() throws Exception {
        JsonNode tree = mapper.readTree("""
                {"id":"M","tipo":"materia","nombre":"M","hijos":[
                  {"tipo":"concepto","nombre":"Sin id"},
                  {"id":"C2","tipo":"concepto","nombre":"  "},
                  {"id":"C3","tipo":"concepto","nombre":"Valido"}
                ]}
                """);

        List<CurriculumConceptRef> concepts = CurriculumConceptRef.collect(tree);

        assertEquals(1, concepts.size());
        assertEquals("C3", concepts.getFirst().id());
    }

    @Test
    void handlesNullAndNonObjectTrees() throws Exception {
        assertTrue(CurriculumConceptRef.collect(null).isEmpty());
        assertTrue(CurriculumConceptRef.collect(mapper.readTree("[]")).isEmpty());
        assertTrue(CurriculumConceptRef.collect(mapper.readTree("{}")).isEmpty());
    }
}
