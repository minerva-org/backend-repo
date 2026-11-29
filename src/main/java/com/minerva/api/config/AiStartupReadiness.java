package com.minerva.api.config;

import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Component;

import com.minerva.api.service.AiServiceClient;

import lombok.RequiredArgsConstructor;
import java.util.logging.Level;
import java.util.logging.Logger;

@Component
@Profile("!test")
@RequiredArgsConstructor
public class AiStartupReadiness implements ApplicationRunner {
    private static final Logger LOGGER =
            Logger.getLogger(AiStartupReadiness.class.getName());
    private final AiServiceClient aiServiceClient;

    @Override
    public void run(ApplicationArguments args) {
        try {
            var health = aiServiceClient.health();
            if (!health.isUp()) {
                LOGGER.log(Level.SEVERE,
                        "MINERVA_AI_READINESS: AI-Service respondió pero no está UP.");
                return;
            }
            LOGGER.log(Level.INFO,
                    "MINERVA_AI_READINESS: AI-Service disponible y comunicándose.");
        } catch (RuntimeException exception) {
            LOGGER.log(Level.SEVERE,
                    "MINERVA_AI_READINESS_ERROR: AI-Service no responde.",
                    exception);
        }
    }
}
