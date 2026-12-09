package com.minerva.api.security;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.authentication.AuthenticationProvider;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;

import com.minerva.api.jwt.JwtAuthenticationFilter;

import lombok.RequiredArgsConstructor;

@Configuration
@EnableWebSecurity
@RequiredArgsConstructor
public class SecurityConfig {

        private final JwtAuthenticationFilter jwtAuthenticationFilter;
        private final AuthenticationProvider authProvider;

        @Bean
        public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
                return http
                                .csrf(csrf -> csrf.disable())
                                .authorizeHttpRequests(authRequest -> authRequest
                                                .requestMatchers("/error").permitAll()
                                                .requestMatchers(HttpMethod.POST, "/auth/login").permitAll()
                                                .requestMatchers(HttpMethod.PUT, "/auth/cambiar-password")
                                                .authenticated()
                                                .requestMatchers(HttpMethod.OPTIONS, "/**").permitAll()
                                                .requestMatchers(HttpMethod.GET, "/actuator/health").permitAll()

                                                .requestMatchers("/api/ai/laboratory/**")
                                                .hasAnyAuthority("DEV", "ROLE_DEV")

                                                .requestMatchers(HttpMethod.GET, "/api/config/periodo-actual")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "ADMIN", "ROLE_ADMIN",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE",
                                                                "ALUMNO", "ROLE_ALUMNO")

                                                .requestMatchers("/api/config/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL")

                                                .requestMatchers(HttpMethod.GET, "/api/planteles/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE",
                                                                "ALUMNO", "ROLE_ALUMNO")

                                                .requestMatchers("/api/planteles/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL")

                                                .requestMatchers(HttpMethod.POST, "/api/periodo/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL")

                                                .requestMatchers(HttpMethod.PUT, "/api/periodo/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL")

                                                .requestMatchers(HttpMethod.DELETE, "/api/periodo/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL")

                                                .requestMatchers(HttpMethod.GET, "/api/periodo/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers(HttpMethod.GET, "/api/quizzes/resumen/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers("/api/instituciones/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL")

                                                .requestMatchers(HttpMethod.POST, "/api/solicitud")
                                                .hasAnyAuthority("ALUMNO", "ROLE_ALUMNO", "DEV", "ROLE_DEV")
                                                .requestMatchers(HttpMethod.GET, "/api/solicitud/solicitudes")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers(HttpMethod.POST, "/api/solicitud/*/aceptar")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers(HttpMethod.DELETE, "/api/solicitud/*/rechazar")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "DOCENTE", "ROLE_DOCENTE")

                                                .requestMatchers(HttpMethod.POST, "/api/solicitud/*/rechazar")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "ALUMNO", "ROLE_ALUMNO")
                                                .requestMatchers(HttpMethod.GET, "/api/personas/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE",
                                                                "ALUMNO", "ROLE_ALUMNO")
                                                .requestMatchers(HttpMethod.POST, "/api/personas/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR")
                                                .requestMatchers(HttpMethod.PUT, "/api/personas/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR")
                                                .requestMatchers(HttpMethod.DELETE, "/api/personas/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR")
                                                .requestMatchers(HttpMethod.PATCH, "/api/personas/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR")

                                                .requestMatchers("/api/files/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")

                                                .requestMatchers(
                                                                "/api/materias/extract")
                                                .hasAnyAuthority(
                                                                "ADMIN", "ROLE_ADMIN",
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR")

                                                .requestMatchers(
                                                                "/api/materias/**",
                                                                "/api/unidades/**",
                                                                "/api/temas/**",
                                                                "/api/conceptos/**",
                                                                "/api/preguntas/**",
                                                                "/api/opciones/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")

                                                .requestMatchers(HttpMethod.GET, "/api/grupos/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE",
                                                                "ALUMNO", "ROLE_ALUMNO")

                                                .requestMatchers(HttpMethod.GET, "/api/grupos/mis-grupos")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE",
                                                                "ALUMNO", "ROLE_ALUMNO")
                                                .requestMatchers("/api/grupos/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")

                                                .requestMatchers(
                                                                HttpMethod.POST,
                                                                "/api/quiz-x-pregunta",
                                                                "/api/quiz-x-pregunta/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers(
                                                                HttpMethod.PATCH,
                                                                "/api/quiz-x-pregunta/{id}")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers(
                                                                HttpMethod.DELETE,
                                                                "/api/quiz-x-pregunta/{id}")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers("/api/quiz-x-pregunta/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers(HttpMethod.POST, "/api/quizzes")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers(
                                                                HttpMethod.PATCH,
                                                                "/api/quizzes/{quizId}")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers(
                                                                HttpMethod.DELETE,
                                                                "/api/quizzes/{quizId}")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")
                                                .requestMatchers("/api/quizzes/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE",
                                                                "ALUMNO", "ROLE_ALUMNO")

                                                .requestMatchers(HttpMethod.POST, "/api/quizzes/*/intentos/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DOCENTE", "ROLE_DOCENTE",
                                                                "ALUMNO", "ROLE_ALUMNO")

                                                .requestMatchers(HttpMethod.GET, "/api/quizzes/*/preguntas")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")

                                                .requestMatchers(HttpMethod.GET, "/api/personas/plantel/*/director")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL")

                                                .requestMatchers(HttpMethod.GET, "/api/estadisticas/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")

                                                .requestMatchers("/api/metrics-assistant/**")
                                                .hasAnyAuthority(
                                                                "DEV", "ROLE_DEV",
                                                                "ADMIN", "ROLE_ADMIN",
                                                                "DIRECTOR_GENERAL", "ROLE_DIRECTOR_GENERAL",
                                                                "DIRECTOR_PLANTEL", "ROLE_DIRECTOR_PLANTEL",
                                                                "COORDINADOR", "ROLE_COORDINADOR",
                                                                "DOCENTE", "ROLE_DOCENTE")

                                                .requestMatchers("/api/**").hasAnyAuthority("DEV", "ROLE_DEV")
                                                .anyRequest().authenticated())
                                .sessionManagement(
                                                sessionManager -> sessionManager
                                                                .sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                                .authenticationProvider(authProvider)
                                .addFilterBefore(new RateLimitFilter(), UsernamePasswordAuthenticationFilter.class)
                                .addFilterBefore(jwtAuthenticationFilter, UsernamePasswordAuthenticationFilter.class)
                                .build();
        }

}