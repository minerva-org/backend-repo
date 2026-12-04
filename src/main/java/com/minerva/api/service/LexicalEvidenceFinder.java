package com.minerva.api.service;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.regex.Pattern;

import com.minerva.api.dto.SourceChunk;

/**
 * Búsqueda léxica exacta del nombre de un concepto sobre todos los
 * fragmentos de las fuentes, priorizando los que parecen una definición.
 */
final class LexicalEvidenceFinder {
    static final int MIN_NAME_LENGTH = 3;

    private static final String DEFINITION_VERBS =
            "(?:es|son|significa|consiste en|se define|se define como|se denomina|"
                    + "se llama|se compone de|se refiere a|representa)";
    private static final String DEFINITION_INTRO =
            "(?:se denomina|se llama|se conoce como|denominamos|llamamos|definimos)";

    private LexicalEvidenceFinder() {
    }

    record Hit(SourceChunk chunk, boolean definition, int occurrences) {
    }

    /** Un fragmento ya normalizado, para no repetir el trabajo por concepto. */
    record IndexedChunk(SourceChunk chunk, String normalized) {
        static IndexedChunk of(SourceChunk chunk) {
            return new IndexedChunk(chunk,
                    " " + TextNormalizer.normalize(chunk.texto()) + " ");
        }
    }

    /** Nombre apto para búsqueda: sin paréntesis ni listas tras una coma. */
    static String searchName(String conceptName) {
        String name = conceptName == null ? "" : conceptName;
        int cut = name.length();
        for (char separator : new char[]{'(', ',', ':'}) {
            int index = name.indexOf(separator);
            if (index > 0 && index < cut) {
                cut = index;
            }
        }
        return TextNormalizer.normalize(name.substring(0, cut));
    }

    /** Definiciones primero y en orden de documento; luego menciones por frecuencia. */
    static List<Hit> find(List<IndexedChunk> chunks, String conceptName) {
        String name = searchName(conceptName);
        if (name.length() < MIN_NAME_LENGTH) {
            return List.of();
        }
        String phrase = " " + name + " ";
        Pattern definition = Pattern.compile(
                " " + Pattern.quote(name) + " " + DEFINITION_VERBS + " "
                        + "| " + DEFINITION_INTRO + " (?:el |la |los |las )?"
                        + Pattern.quote(name) + " ");
        List<Hit> hits = new ArrayList<>();
        for (IndexedChunk indexed : chunks) {
            int occurrences = countOccurrences(indexed.normalized(), phrase);
            if (occurrences == 0) {
                continue;
            }
            hits.add(new Hit(indexed.chunk(),
                    definition.matcher(indexed.normalized()).find(),
                    occurrences));
        }
        hits.sort(Comparator
                .comparing((Hit hit) -> !hit.definition())
                .thenComparing((Hit first, Hit second) -> first.definition()
                        ? 0
                        : Integer.compare(second.occurrences(), first.occurrences()))
                .thenComparing(hit -> hit.chunk().documentoId())
                .thenComparingInt(hit -> hit.chunk().indice()));
        return List.copyOf(hits);
    }

    private static int countOccurrences(String text, String phrase) {
        int count = 0;
        int from = 0;
        while ((from = text.indexOf(phrase, from)) >= 0) {
            count++;
            from += phrase.length() - 1;
        }
        return count;
    }
}
