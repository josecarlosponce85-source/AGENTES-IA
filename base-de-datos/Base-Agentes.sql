-- =====================================================================
-- Base de datos de los agentes de IA (Gerente + Logística)
-- Para PostgreSQL / Supabase. Mismas tablas que la plantilla de Google Sheets:
-- config, contactos, talleres, lotes, registro, pendientes.
-- Ejecutar completo una sola vez (en Supabase: SQL Editor → pegar → Run).
-- =====================================================================

-- Zona horaria de la empresa
SET TIME ZONE 'America/Sao_Paulo';

-- ---------------------------------------------------------------------
-- 1. CONFIG: lo que decide el dueño en la entrevista de configuración
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS config (
    clave        TEXT PRIMARY KEY,
    valor        TEXT NOT NULL DEFAULT '',
    descripcion  TEXT,
    actualizado  TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO config (clave, valor, descripcion) VALUES
    ('empresa_nombre',              'Mi Empresa',        'Nombre que usa el agente al presentarse'),
    ('dueno_nombre',                'Wilder',            'Nombre del dueño'),
    ('dueno_whatsapp',              '5511999999999',     'WhatsApp del dueño, solo números, con 55'),
    ('dueno_email',                 'dueno@ejemplo.com', 'Correo para el resumen diario y el registro de autorizaciones'),
    ('modo_prueba',                 'si',                'si = los mensajes a talleres llegan primero al dueño como BORRADOR'),
    ('margen_faltantes_pct',        '1',                 'Diferencia aceptada entre enviado y terminado, en %'),
    ('frecuencia_seguimiento_dias', '2',                 'Cada cuántos días se pregunta a los talleres cómo va'),
    ('max_insistencias',            '2',                 'Seguimientos sin respuesta antes de avisar al dueño'),
    ('aviso_atraso_dias',           '1',                 'Desde cuántos días de atraso se avisa al dueño'),
    ('politica_pago_defecto',       'B',                 'A = pago al recibir; B = en partes; C = como hoy'),
    ('pct_primer_pago_defecto',     '75',                'Política B: % que se paga al recibir'),
    ('plazo_revision_dias_defecto', '7',                 'Política B: días hasta liberar el resto'),
    ('prefijo_lote',                'LOT',               'Prefijo de los códigos de lote'),
    ('hora_preguntas_dueno',        '08:30',             'Hora en que el Gerente manda las preguntas del día')
ON CONFLICT (clave) DO NOTHING;

-- ---------------------------------------------------------------------
-- 2. TALLERES: ficha de cada taller (se llena una sola vez)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS talleres (
    taller_id            TEXT PRIMARY KEY,                      -- ej. T01
    nombre               TEXT NOT NULL,
    whatsapp             TEXT,                                  -- solo números
    etapas               TEXT,                                  -- corte, costura, terminación, todo
    terceriza            TEXT NOT NULL DEFAULT 'no'
                         CHECK (terceriza IN ('no', 'parte', 'todo')),
    precio_pieza         NUMERIC(10,2),                         -- lo pone el dueño
    politica_pago        CHAR(1) CHECK (politica_pago IN ('A', 'B', 'C')),
    pct_primer_pago      NUMERIC(5,2) CHECK (pct_primer_pago BETWEEN 0 AND 100),
    plazo_revision_dias  INTEGER CHECK (plazo_revision_dias >= 0),
    tope_vale            NUMERIC(10,2),
    relacion_cercana     BOOLEAN NOT NULL DEFAULT FALSE,        -- amigo o familia del dueño
    tono                 TEXT DEFAULT 'normal',                 -- cómo quiere el dueño que se le hable
    plazo_habitual_dias  INTEGER,
    notas                TEXT,
    activo               BOOLEAN NOT NULL DEFAULT TRUE,
    creado               TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------
-- 3. CONTACTOS: quién es quién en WhatsApp
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS contactos (
    id          BIGSERIAL PRIMARY KEY,
    whatsapp    TEXT NOT NULL UNIQUE,                           -- solo números, con 55 y DDD
    nombre      TEXT NOT NULL,
    rol         TEXT NOT NULL
                CHECK (rol IN ('dueno', 'encargado', 'cortador', 'taller')),
    taller_id   TEXT REFERENCES talleres (taller_id) ON UPDATE CASCADE,
    notas       TEXT,
    activo      BOOLEAN NOT NULL DEFAULT TRUE,
    creado      TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT contacto_taller_tiene_id CHECK (rol <> 'taller' OR taller_id IS NOT NULL)
);

-- Busca un contacto por los últimos 8 dígitos (WhatsApp a veces quita el 9)
CREATE INDEX IF NOT EXISTS contactos_ultimos8_idx ON contactos (right(whatsapp, 8));

-- ---------------------------------------------------------------------
-- 4. LOTES: cada lote de producción
-- Estados: Decidido → Cortado → Enviado → En costura → Terminado →
--          Recibido → Terminación interna → En stock
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS lotes (
    codigo                      TEXT PRIMARY KEY,               -- ej. LOT-0001
    producto                    TEXT NOT NULL,
    color                       TEXT,
    talla                       TEXT,
    cantidad_cortada            INTEGER CHECK (cantidad_cortada >= 0),
    taller_id                   TEXT REFERENCES talleres (taller_id) ON UPDATE CASCADE,
    estado                      TEXT NOT NULL DEFAULT 'Decidido'
                                CHECK (estado IN ('Decidido', 'Cortado', 'Enviado', 'En costura',
                                                  'Terminado', 'Recibido', 'Terminación interna', 'En stock')),
    fecha_cortado               DATE,
    fecha_enviado               DATE,
    conteo_taller_recibir       INTEGER CHECK (conteo_taller_recibir >= 0),  -- lo que contó el taller al recibir
    fecha_prometida             DATE,
    piezas_listas               INTEGER CHECK (piezas_listas >= 0),
    piezas_terminadas           INTEGER CHECK (piezas_terminadas >= 0),
    fecha_terminado             DATE,
    recibido_confirmado         BOOLEAN,                        -- confirmado por el encargado o el dueño
    fecha_recibido              DATE,
    vales_total                 NUMERIC(10,2) NOT NULL DEFAULT 0,
    monto_pagado                NUMERIC(10,2) NOT NULL DEFAULT 0,
    monto_retenido              NUMERIC(10,2) NOT NULL DEFAULT 0,
    estado_pago                 TEXT NOT NULL DEFAULT 'pendiente'
                                CHECK (estado_pago IN ('pendiente', 'parcial', 'retenido', 'pagado')),
    fallas                      TEXT,                           -- "pocas", "varias", "muchas" o número
    datos_faltantes             TEXT,
    ultimo_seguimiento          DATE,
    seguimientos_sin_respuesta  INTEGER NOT NULL DEFAULT 0,
    notas                       TEXT,
    creado                      TIMESTAMPTZ NOT NULL DEFAULT now(),
    actualizado                 TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- un lote no puede quedar Recibido sin confirmación
    CONSTRAINT recibido_requiere_confirmacion
        CHECK (estado NOT IN ('Recibido', 'Terminación interna', 'En stock') OR recibido_confirmado IS TRUE)
);

CREATE INDEX IF NOT EXISTS lotes_estado_idx ON lotes (estado);
CREATE INDEX IF NOT EXISTS lotes_taller_idx ON lotes (taller_id);

-- Código de lote automático: LOT-0001, LOT-0002...
CREATE SEQUENCE IF NOT EXISTS lote_numero_seq START 1;

CREATE OR REPLACE FUNCTION nuevo_codigo_lote() RETURNS TEXT
LANGUAGE sql AS $$
    SELECT COALESCE((SELECT valor FROM config WHERE clave = 'prefijo_lote'), 'LOT')
           || '-' || lpad(nextval('lote_numero_seq')::text, 4, '0');
$$;

ALTER TABLE lotes ALTER COLUMN codigo SET DEFAULT nuevo_codigo_lote();

-- Fecha de última modificación automática
CREATE OR REPLACE FUNCTION tocar_actualizado() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    NEW.actualizado := now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS lotes_actualizado ON lotes;
CREATE TRIGGER lotes_actualizado BEFORE UPDATE ON lotes
    FOR EACH ROW EXECUTE FUNCTION tocar_actualizado();

-- ---------------------------------------------------------------------
-- 5. REGISTRO: historial de todo lo que pasa (no se borra)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS registro (
    id       BIGSERIAL PRIMARY KEY,
    fecha    TIMESTAMPTZ NOT NULL DEFAULT now(),
    codigo   TEXT REFERENCES lotes (codigo) ON UPDATE CASCADE,
    tipo     TEXT NOT NULL
             CHECK (tipo IN ('mensaje_recibido', 'corte', 'entrega', 'recepcion_taller', 'seguimiento',
                             'terminado', 'recibido', 'vale', 'pago', 'falla', 'falla_taller',
                             'autorizacion', 'otro')),
    quien    TEXT,                                              -- "Wilder (dueno)"
    monto    NUMERIC(10,2),                                     -- para vales y pagos
    detalle  TEXT
);

CREATE INDEX IF NOT EXISTS registro_codigo_idx ON registro (codigo);
CREATE INDEX IF NOT EXISTS registro_fecha_idx ON registro (fecha DESC);

-- El registro es historial: no se puede editar ni borrar
CREATE OR REPLACE FUNCTION registro_solo_agregar() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'El registro es historial: no se puede modificar ni borrar.';
END;
$$;

DROP TRIGGER IF EXISTS registro_bloqueo ON registro;
CREATE TRIGGER registro_bloqueo BEFORE UPDATE OR DELETE ON registro
    FOR EACH ROW EXECUTE FUNCTION registro_solo_agregar();

-- ---------------------------------------------------------------------
-- 6. PENDIENTES: lo que necesita una respuesta del dueño
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pendientes (
    id       BIGSERIAL PRIMARY KEY,
    fecha    TIMESTAMPTZ NOT NULL DEFAULT now(),
    para     TEXT NOT NULL DEFAULT 'dueno',
    tipo     TEXT NOT NULL DEFAULT 'info'
             CHECK (tipo IN ('pide_decision', 'urgente', 'dato_faltante', 'info')),
    codigo   TEXT REFERENCES lotes (codigo) ON UPDATE CASCADE,
    texto    TEXT NOT NULL,
    estado   TEXT NOT NULL DEFAULT 'abierto' CHECK (estado IN ('abierto', 'cerrado')),
    cerrado  TIMESTAMPTZ,
    respuesta_dueno TEXT
);

CREATE INDEX IF NOT EXISTS pendientes_abiertos_idx ON pendientes (estado) WHERE estado = 'abierto';

-- =====================================================================
-- VISTAS: lo que el Gerente lee cada mañana
-- =====================================================================

-- Valor numérico de una clave de config
CREATE OR REPLACE FUNCTION cfg_num(p_clave TEXT, p_defecto NUMERIC) RETURNS NUMERIC
LANGUAGE sql STABLE AS $$
    SELECT COALESCE(NULLIF((SELECT valor FROM config WHERE clave = p_clave), '')::numeric, p_defecto);
$$;

-- Lotes con el saldo calculado
CREATE OR REPLACE VIEW v_lotes AS
SELECT
    l.*,
    t.nombre                                          AS taller_nombre,
    t.relacion_cercana,
    COALESCE(l.cantidad_cortada, l.conteo_taller_recibir)                       AS cantidad_enviada,
    COALESCE(l.cantidad_cortada, l.conteo_taller_recibir) - l.piezas_terminadas AS diferencia,
    COALESCE(l.piezas_terminadas, l.cantidad_cortada, l.conteo_taller_recibir, 0)
        * COALESCE(t.precio_pieza, 0) - l.vales_total - l.monto_pagado          AS saldo,
    COALESCE(t.politica_pago, (SELECT valor FROM config WHERE clave = 'politica_pago_defecto')) AS politica_pago
FROM lotes l
LEFT JOIN talleres t ON t.taller_id = l.taller_id;

-- Lotes con datos obligatorios faltantes (según el estado al que llegaron)
CREATE OR REPLACE VIEW v_lotes_incompletos AS
WITH orden AS (
    SELECT l.*, array_position(ARRAY['Decidido','Cortado','Enviado','En costura','Terminado',
                                     'Recibido','Terminación interna','En stock'], l.estado) AS n
    FROM lotes l
)
SELECT codigo, producto, color, talla, taller_id, estado,
       concat_ws(', ',
           CASE WHEN n >= 2 AND cantidad_cortada IS NULL      THEN 'cantidad_cortada' END,
           CASE WHEN n >= 2 AND taller_id IS NULL             THEN 'taller_id' END,
           CASE WHEN n >= 3 AND fecha_enviado IS NULL         THEN 'fecha_enviado' END,
           CASE WHEN n >= 4 AND conteo_taller_recibir IS NULL THEN 'conteo_taller_recibir' END,
           CASE WHEN n >= 4 AND fecha_prometida IS NULL       THEN 'fecha_prometida' END,
           CASE WHEN n >= 5 AND piezas_terminadas IS NULL     THEN 'piezas_terminadas' END
       ) AS faltan
FROM orden
WHERE (n >= 2 AND (cantidad_cortada IS NULL OR taller_id IS NULL))
   OR (n >= 3 AND fecha_enviado IS NULL)
   OR (n >= 4 AND (conteo_taller_recibir IS NULL OR fecha_prometida IS NULL))
   OR (n >= 5 AND piezas_terminadas IS NULL);

-- Lotes atrasados (todavía no terminados y con fecha prometida vencida)
CREATE OR REPLACE VIEW v_lotes_atrasados AS
SELECT codigo, producto, color, talla, taller_nombre, relacion_cercana, fecha_prometida,
       (current_date - fecha_prometida) AS dias_atraso
FROM v_lotes
WHERE estado IN ('Cortado', 'Enviado', 'En costura')
  AND fecha_prometida < current_date;

-- Diferencias entre enviado y terminado que superan el margen del dueño
CREATE OR REPLACE VIEW v_diferencias AS
SELECT codigo, producto, taller_nombre, cantidad_enviada, piezas_terminadas, diferencia
FROM v_lotes
WHERE cantidad_enviada > 0
  AND piezas_terminadas IS NOT NULL
  AND abs(diferencia)::numeric / cantidad_enviada * 100 > cfg_num('margen_faltantes_pct', 1);

-- Saldos retenidos (política B) que ya se pueden liberar
CREATE OR REPLACE VIEW v_retenidos_para_liberar AS
SELECT l.codigo, l.producto, t.nombre AS taller_nombre, l.monto_retenido, l.fecha_recibido,
       l.fecha_recibido + COALESCE(t.plazo_revision_dias,
                                   cfg_num('plazo_revision_dias_defecto', 7)::int) AS liberar_desde
FROM lotes l
JOIN talleres t ON t.taller_id = l.taller_id
WHERE COALESCE(t.politica_pago, 'B') = 'B'
  AND l.monto_retenido > 0
  AND l.fecha_recibido IS NOT NULL
  AND l.fecha_recibido + COALESCE(t.plazo_revision_dias,
                                  cfg_num('plazo_revision_dias_defecto', 7)::int) <= current_date;

-- Historial de calidad por taller
CREATE OR REPLACE VIEW v_calidad_talleres AS
SELECT t.taller_id, t.nombre, t.relacion_cercana,
       count(l.codigo)                                                  AS lotes,
       count(*) FILTER (WHERE l.fecha_terminado > l.fecha_prometida)    AS entregas_atrasadas,
       count(*) FILTER (WHERE l.fallas IS NOT NULL AND l.fallas <> '')  AS lotes_con_fallas,
       COALESCE(sum(COALESCE(l.cantidad_cortada, l.conteo_taller_recibir) - l.piezas_terminadas)
                FILTER (WHERE l.piezas_terminadas IS NOT NULL), 0)      AS piezas_faltantes
FROM talleres t
LEFT JOIN lotes l ON l.taller_id = t.taller_id
GROUP BY t.taller_id, t.nombre, t.relacion_cercana;

-- Pendientes abiertos con cuántos días llevan
CREATE OR REPLACE VIEW v_pendientes_abiertos AS
SELECT id, tipo, codigo, texto, fecha, (current_date - fecha::date) AS dias_abierto
FROM pendientes
WHERE estado = 'abierto'
ORDER BY CASE tipo WHEN 'urgente' THEN 0 WHEN 'pide_decision' THEN 1 WHEN 'dato_faltante' THEN 2 ELSE 3 END,
         fecha;

-- =====================================================================
-- DATOS DE EJEMPLO (borrar antes de usar con un cliente real)
-- =====================================================================
INSERT INTO talleres (taller_id, nombre, whatsapp, etapas, terceriza, precio_pieza, politica_pago,
                      pct_primer_pago, plazo_revision_dias, tope_vale, relacion_cercana, tono, plazo_habitual_dias, notas)
VALUES
    ('T01', 'Oficina María', '5511966666666', 'costura', 'no',    4.50, 'B', 75, 7,  500, FALSE, 'normal',             7,  NULL),
    ('T02', 'Oficina João',  '5511955555555', 'costura', 'parte', 4.00, 'A', NULL, NULL, 300, TRUE, 'suave, sin reclamar', 10, 'Amigo del dueño')
ON CONFLICT (taller_id) DO NOTHING;

INSERT INTO contactos (whatsapp, nombre, rol, taller_id, notas) VALUES
    ('5511999999999', 'Wilder',   'dueno',     NULL,  'Dueño'),
    ('5511988888888', 'Jhonatan', 'encargado', NULL,  'Encargado físico'),
    ('5511977777777', 'Paulo',    'cortador',  NULL,  NULL),
    ('5511966666666', 'María',    'taller',    'T01', NULL),
    ('5511955555555', 'João',     'taller',    'T02', NULL)
ON CONFLICT (whatsapp) DO NOTHING;

INSERT INTO lotes (producto, color, talla, cantidad_cortada, taller_id, estado, fecha_cortado, fecha_enviado,
                   conteo_taller_recibir, fecha_prometida, vales_total, ultimo_seguimiento, notas)
SELECT 'Camisa', 'Rosa', 'M', 1000, 'T01', 'En costura', DATE '2026-12-20', DATE '2026-12-20',
       1000, DATE '2026-12-28', 500, DATE '2026-12-20', 'Ejemplo: borrar antes de usar'
WHERE NOT EXISTS (SELECT 1 FROM lotes);

-- Fin
