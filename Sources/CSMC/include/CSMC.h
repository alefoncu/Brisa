#pragma once
#include <stdint.h>
#include <stdbool.h>

// Acceso al SMC de SOLO LECTURA. No existe ninguna función de escritura.
bool smc_open(void);
void smc_close(void);
/// Lee una clave de 4 caracteres (p. ej. "F0Ac"). Devuelve false si no existe o el tipo no se entiende.
bool smc_read(const char *key, double *value);
/// Número total de claves del SMC (0 si no se puede leer).
uint32_t smc_key_count(void);
/// Nombre de la clave en la posición index; out debe tener 5 bytes.
bool smc_key_at(uint32_t index, char *out);
