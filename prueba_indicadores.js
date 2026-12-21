const configuracion = {
    nombre: "Editor de prueba",
    version: "1.0.0",
    opciones: {
        tema: "oscuro",
        mostrarGuias: true,
        ventana: {
            ancho: 1280,
            alto: 720
        }
    },
    usuarios: [
        {
            id: 1,
            nombre: "Ana",
            permisos: ["leer", "escribir"]
        },
        {
            id: 2,
            nombre: "Luis",
            permisos: ["leer"]
        }
    ]
};

function iniciarAplicacion(config) {
    if (!config || !config.opciones) {
        throw new Error("Configuración inválida");
    }

    const estado = {
        iniciada: true,
        fecha: new Date().toISOString()
    };

    for (const usuario of config.usuarios) {
        console.log(`Usuario: ${usuario.nombre}`);
    }

    return estado;
}

const resultado = iniciarAplicacion(configuracion);
console.log(resultado);
