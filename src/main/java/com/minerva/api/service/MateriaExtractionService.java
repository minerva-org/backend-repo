package com.minerva.api.service;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.ArrayList;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.logging.Level;
import java.util.logging.Logger;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import com.minerva.api.User.Roles;
import com.minerva.api.User.User;
import com.minerva.api.security.RolAutorizacion;
import com.minerva.api.model.ExtraccionDocumento;
import com.minerva.api.model.ExtraccionDocumentoId;
import com.minerva.api.repository.ExtraccionDocumentoRepository;
import java.time.Instant;

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@Service
public class MateriaExtractionService {
    private static final String PROCESS_MATERIA_PLAN = "MATERIA_PLAN";
    private static final String PROMPT_VERSION = "v1";
    private static final Logger LOGGER =
            Logger.getLogger(MateriaExtractionService.class.getName());

    private static final long MAX_FILE_SIZE = 10L * 1024 * 1024;
    private static final byte[] PDF_SIGNATURE =
            "%PDF-".getBytes(StandardCharsets.US_ASCII);
    private static final int CACHE_LIMIT = 256;

    private final AiLaboratoryClient aiLaboratoryClient;
    private final ExtraccionDocumentoRepository extraccionDocumentoRepository;
    private final ObjectMapper objectMapper;
    private final Map<String, String> taskChecksums =
            new java.util.concurrent.ConcurrentHashMap<>();
    private final Map<String, JsonNode> cachedTaskResults =
            new java.util.concurrent.ConcurrentHashMap<>();
    private final Map<String, JsonNode> extractionCache =
            new LinkedHashMap<>(CACHE_LIMIT, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(Map.Entry<String, JsonNode> eldest) {
                    return size() > CACHE_LIMIT;
                }
            };

    @Autowired
    public MateriaExtractionService(
            AiLaboratoryClient aiLaboratoryClient,
            ExtraccionDocumentoRepository extraccionDocumentoRepository,
            ObjectMapper objectMapper) {
        this.aiLaboratoryClient = aiLaboratoryClient;
        this.extraccionDocumentoRepository = extraccionDocumentoRepository;
        this.objectMapper = objectMapper;
    }

    MateriaExtractionService(AiLaboratoryClient aiLaboratoryClient) {
        this(aiLaboratoryClient, null, new ObjectMapper());
    }

    public ResponseEntity<JsonNode> extract(MultipartFile file, User usuario) {
        validarRol(usuario);
        byte[] content = validarPdf(file);
        String checksum = sha256Hex(content);

        synchronized (extractionCache) {
            JsonNode cached = extractionCache.get(checksum);
            if (cached != null) {
                LOGGER.log(Level.INFO,
                        "Extraccion reutilizada por checksum: checksum={0}, rol={1}",
                        new Object[]{checksumPrefix(checksum), RolAutorizacion.obtenerRol(usuario)});
                return ResponseEntity.ok(cached);
            }
        }

        ExtraccionDocumentoId cacheId = cacheId(checksum);
        var persisted = extraccionDocumentoRepository == null
                ? java.util.Optional.<ExtraccionDocumento>empty()
                : extraccionDocumentoRepository.findById(cacheId);
        if (persisted.isPresent()) {
            try {
                JsonNode cached = objectMapper.readTree(
                        persisted.get().getResultadoJson());
                synchronized (extractionCache) {
                    extractionCache.put(checksum, cached);
                }
                LOGGER.log(Level.INFO,
                        "Extraccion reutilizada desde pgvector-cache: checksum={0}",
                        checksumPrefix(checksum));
                return ResponseEntity.ok(cached);
            } catch (tools.jackson.core.JacksonException exception) {
                throw new IllegalStateException(
                        "La cache persistida contiene JSON invalido.",
                        exception);
            }
        }

        LOGGER.log(Level.INFO,
                "Enviando PDF a AI-Service: checksum={0}, archivo={1}, bytes={2}, rol={3}",
                new Object[]{
                        checksumPrefix(checksum),
                        file.getOriginalFilename(),
                        file.getSize(),
                        RolAutorizacion.obtenerRol(usuario)
                });
        ResponseEntity<JsonNode> response;
        try {
            response = aiLaboratoryClient.extractDocument(file);
        } catch (RuntimeException exception) {
            LOGGER.log(Level.WARNING,
                    "Fallo al contactar AI-Service: checksum={0}, error={1}",
                    new Object[]{checksumPrefix(checksum), exception.getClass().getSimpleName()});
            throw exception;
        }
        LOGGER.log(Level.INFO,
                "Respuesta de extraccion: checksum={0}, status={1}, rol={2}",
                new Object[]{checksumPrefix(checksum), response.getStatusCode().value(),
                        RolAutorizacion.obtenerRol(usuario)});
        if (response.getStatusCode().value() == 200) {
            JsonNode tree = response.getBody();
            List<String> errors = validateTree(tree);
            if (!errors.isEmpty()) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_CONTENT,
                        "El archivo no contiene una jerarquia valida.",
                        new IllegalArgumentException(String.join(" | ", errors)));
            }
            synchronized (extractionCache) {
                extractionCache.put(checksum, tree);
            }
            guardarExtraccionPersistida(checksum, tree);
        }
        return response;
    }

    public JsonNode startExtraction(MultipartFile file, User usuario) {
        validarRol(usuario);
        byte[] content = validarPdf(file);
        String checksum = sha256Hex(content);

        synchronized (extractionCache) {
            JsonNode cached = extractionCache.get(checksum);
            if (cached != null) {
                JsonNode taskResponse = objectMapper.createObjectNode();
                String tareaId = registerCachedTask(checksum, cached);
                ((tools.jackson.databind.node.ObjectNode) taskResponse)
                        .put("tareaId", tareaId);
                return taskResponse;
            }
        }

        ExtraccionDocumentoId cacheId = cacheId(checksum);
        var persisted = extraccionDocumentoRepository == null
                ? java.util.Optional.<ExtraccionDocumento>empty()
                : extraccionDocumentoRepository.findById(cacheId);
        if (persisted.isPresent()) {
            try {
                JsonNode cached = objectMapper.readTree(
                        persisted.get().getResultadoJson());
                synchronized (extractionCache) {
                    extractionCache.put(checksum, cached);
                }
                JsonNode taskResponse = objectMapper.createObjectNode();
                String tareaId = registerCachedTask(checksum, cached);
                ((tools.jackson.databind.node.ObjectNode) taskResponse)
                        .put("tareaId", tareaId);
                return taskResponse;
            } catch (tools.jackson.core.JacksonException exception) {
                throw new IllegalStateException(
                        "La cache persistida contiene JSON invalido.",
                        exception);
            }
        }
        JsonNode response =
                aiLaboratoryClient.createDocumentExtractionTask(file);
        JsonNode tareaIdNode = response.get("tareaId");
        if (tareaIdNode != null && tareaIdNode.isTextual()) {
            taskChecksums.put(tareaIdNode.asText(), checksum);
        }
        return response;
    }

    public JsonNode getExtractionTask(String tareaId) {
        JsonNode cachedResult = cachedTaskResults.get(tareaId);
        if (cachedResult != null) {
            JsonNode status = objectMapper.createObjectNode();
            ((tools.jackson.databind.node.ObjectNode) status)
                    .put("tareaId", tareaId)
                    .put("tipo", "EXTRACCION_MATERIA")
                    .put("estado", "COMPLETADA")
                    .put("progreso", "Extraccion reutilizada")
                    .putNull("error")
                    .set("resultado", cachedResult.deepCopy());
            return status;
        }
        JsonNode status = aiLaboratoryClient.getTask(tareaId);
        if (status != null
                && "COMPLETADA".equals(status.path("estado").asText())) {
            String checksum = taskChecksums.remove(tareaId);
            if (checksum != null
                    && status.path("resultado").isObject()) {
                guardarExtraccionPersistida(
                        checksum,
                        status.path("resultado"));
            }
        }
        return status;
    }

    public void cancelExtractionTask(String tareaId) {
        if (cachedTaskResults.remove(tareaId) != null) {
            return;
        }
        aiLaboratoryClient.deleteTask(tareaId);
    }

    private String registerCachedTask(String checksum, JsonNode result) {
        String tareaId = "cache-" + checksum;
        cachedTaskResults.put(tareaId, result);
        return tareaId;
    }

    private ExtraccionDocumentoId cacheId(String checksum) {
        ExtraccionDocumentoId id = new ExtraccionDocumentoId();
        id.setChecksumSha256(checksum);
        id.setTipoProceso(PROCESS_MATERIA_PLAN);
        id.setPromptVersion(PROMPT_VERSION);
        return id;
    }

    private void guardarExtraccionPersistida(
            String checksum,
            JsonNode tree) {
        if (extraccionDocumentoRepository == null) {
            return;
        }
        try {
            ExtraccionDocumento cache =
                    extraccionDocumentoRepository
                            .findById(cacheId(checksum))
                            .orElseGet(ExtraccionDocumento::new);
            cache.setId(cacheId(checksum));
            cache.setModelo("materia-extraction");
            cache.setResultadoJson(objectMapper.writeValueAsString(tree));
            cache.setCaracterCount(
                    tree.toString().length());
            Instant now = Instant.now();
            if (cache.getCreadoEn() == null) {
                cache.setCreadoEn(now);
            }
            cache.setActualizadoEn(now);
            extraccionDocumentoRepository.save(cache);
        } catch (tools.jackson.core.JacksonException exception) {
            throw new IllegalStateException(
                    "No se pudo serializar la extraccion curricular.",
                    exception);
        }
    }

    private void validarRol(User usuario) {
        if (usuario == null) {
            throw new ResponseStatusException(
                    HttpStatus.FORBIDDEN,
                    "No tienes permiso para extraer el contenido de materias.");
        }
        Roles rol = RolAutorizacion.obtenerRol(usuario);
        if (rol != Roles.ADMIN
                && rol != Roles.DEV
                && rol != Roles.DIRECTOR_GENERAL
                && rol != Roles.DIRECTOR_PLANTEL
                && rol != Roles.COORDINADOR) {
            throw new ResponseStatusException(
                    HttpStatus.FORBIDDEN,
                    "No tienes permiso para extraer el contenido de materias.");
        }
    }

    private byte[] validarPdf(MultipartFile file) {
        if (file == null || file.isEmpty()) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Selecciona un archivo PDF.");
        }
        if (file.getSize() > MAX_FILE_SIZE) {
            throw new ResponseStatusException(
                    HttpStatus.valueOf(413),
                    "El archivo supera el limite permitido de 10 MiB.");
        }
        String originalName = file.getOriginalFilename();
        if (originalName == null
                || !originalName.toLowerCase(Locale.ROOT).endsWith(".pdf")) {
            throw new ResponseStatusException(
                    HttpStatus.UNSUPPORTED_MEDIA_TYPE,
                    "Solo se permiten archivos PDF.");
        }

        final byte[] content;
        try {
            content = file.getBytes();
        } catch (IOException exception) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "No se pudo leer el archivo.",
                    exception);
        }
        if (!hasPdfSignature(content)) {
            throw new ResponseStatusException(
                    HttpStatus.UNSUPPORTED_MEDIA_TYPE,
                    "El contenido no parece ser un PDF valido.");
        }
        return content;
    }

    private boolean hasPdfSignature(byte[] content) {
        if (content == null || content.length < PDF_SIGNATURE.length) {
            return false;
        }
        for (int offset = 0; offset <= content.length - PDF_SIGNATURE.length; offset++) {
            boolean matches = true;
            for (int index = 0; index < PDF_SIGNATURE.length; index++) {
                if (content[offset + index] != PDF_SIGNATURE[index]) {
                    matches = false;
                    break;
                }
            }
            if (matches) {
                return true;
            }
        }
        return false;
    }

    private List<String> validateTree(JsonNode tree) {
        List<String> errors = new ArrayList<>();
        if (tree == null || !tree.isObject()) {
            return List.of("La respuesta no contiene un objeto JSON.");
        }
        JsonNode units = tree.get("units");
        if (units == null || !units.isArray() || units.isEmpty()) {
            return List.of("No se identifico una jerarquia academica utilizable.");
        }
        for (int unitIndex = 0; unitIndex < units.size(); unitIndex++) {
            JsonNode unit = units.get(unitIndex);
            String unitPath = "$.units[" + unitIndex + "]";
            if (!unit.isObject() || !validName(unit.get("name"))) {
                errors.add(unitPath + ".name: se requiere texto no vacio.");
            }
            JsonNode topics = unit.get("topics");
            if (topics == null || !topics.isArray() || topics.isEmpty()) {
                errors.add(unitPath + ".topics: se requiere al menos un tema.");
                continue;
            }
            for (int topicIndex = 0; topicIndex < topics.size(); topicIndex++) {
                JsonNode topic = topics.get(topicIndex);
                String topicPath = unitPath + ".topics[" + topicIndex + "]";
                if (!topic.isObject() || !validName(topic.get("name"))) {
                    errors.add(topicPath + ".name: se requiere texto no vacio.");
                }
                JsonNode concepts = topic.get("concepts");
                if (concepts == null || !concepts.isArray() || concepts.isEmpty()) {
                    errors.add(topicPath + ".concepts: se requiere al menos un concepto.");
                    continue;
                }
                for (int conceptIndex = 0; conceptIndex < concepts.size(); conceptIndex++) {
                    JsonNode concept = concepts.get(conceptIndex);
                    if (!concept.isObject()
                            || !validName(concept.get("name"))) {
                        errors.add(topicPath + ".concepts[" + conceptIndex
                                + "].name: se requiere texto no vacio.");
                    }
                }
            }
        }
        return errors;
    }

    private boolean validName(JsonNode name) {
        return name != null && name.isString() && !name.asString().isBlank();
    }

    private String sha256Hex(byte[] content) {
        try {
            return HexFormat.of()
                    .formatHex(MessageDigest.getInstance("SHA-256").digest(content));
        } catch (NoSuchAlgorithmException exception) {
            throw new IllegalStateException("SHA-256 no disponible", exception);
        }
    }

    private String checksumPrefix(String checksum) {
        return checksum.substring(0, Math.min(12, checksum.length()));
    }
}
