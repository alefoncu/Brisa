#pragma once
#include <stdbool.h>

// Solo dos operaciones sobre el ventilador 0. No hay escritura genérica de claves.
/// Fija el ventilador en modo manual a `rpm`.
bool smc_fan_force(float rpm);
/// Devuelve el ventilador al control de macOS.
bool smc_fan_auto(void);
