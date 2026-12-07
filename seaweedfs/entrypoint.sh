#!/bin/sh
# Arranque de SeaweedFS con autenticación S3 obligatoria. Sin un archivo de
# identidades, SeaweedFS acepta peticiones anónimas y cualquiera con acceso al
# puerto 9000 podría leer o escribir documentos privados.
set -eu

# Las credenciales llegan por variables de entorno (nunca incrustadas en el
# código); se aborta el arranque si faltan para no levantar un S3 abierto.
: "${MINIO_ROOT_USER:?MINIO_ROOT_USER no definida}"
: "${MINIO_ROOT_PASSWORD:?MINIO_ROOT_PASSWORD no definida}"

# El archivo se genera en /tmp en cada arranque para no persistir secretos en
# el volumen de datos. Las credenciales no deben contener comillas dobles.
cat > /tmp/s3.json <<EOF
{
  "identities": [
    {
      "name": "vaporshelf",
      "credentials": [
        {
          "accessKey": "${MINIO_ROOT_USER}",
          "secretKey": "${MINIO_ROOT_PASSWORD}"
        }
      ],
      "actions": ["Admin", "Read", "List", "Tagging", "Write"]
    }
  ]
}
EOF

# -ip.bind=0.0.0.0 fuerza la escucha en todas las interfaces (evita fallos en localhost).
exec weed server -dir=/data -ip.bind=0.0.0.0 -filer -s3 -s3.port=9000 \
  -s3.config=/tmp/s3.json
