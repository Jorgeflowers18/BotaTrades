//+------------------------------------------------------------------+
//|                                                        Setup.mqh |
//|                      Estrategia Accel - Máquina de estados       |
//+------------------------------------------------------------------+
//| QUÉ HACE ESTE ARCHIVO                                            |
//|  Lleva la cuenta de en qué paso de la estrategia estamos.        |
//|                                                                  |
//| QUÉ ES UNA MÁQUINA DE ESTADOS                                    |
//|  El setup siempre está en UN estado. En cada tick se revisan las |
//|  condiciones para avanzar al siguiente estado o para cancelar y  |
//|  volver al inicio. Así la estrategia avanza paso a paso:         |
//|                                                                  |
//|   ESPERANDO_RUPTURA --(se rompe una línea)--> ESPERANDO_RECHAZO  |
//|   ESPERANDO_RECHAZO --(vela de M5 vuelve)---> RECHAZO            |
//|   RECHAZO --(esa vela cierra por fuera)-----> ESPERANDO_RECHAZO  |
//|   (dentro de RECHAZO se marca la línea de estructura en M1)      |
//|   RECHAZO --(cierre tras la estructura + Gap)-> ORDEN_PENDIENTE  |
//|   ORDEN_PENDIENTE --(precio llega al borde)--> ESPERANDO_RUPTURA |
//|   cualquiera --(cancelación)----------------> ESPERANDO_RUPTURA  |
//|                                                                  |
//| Fase 2: ruptura de una línea de liquidez => permiso de trading.  |
//|  - Ruptura de un máximo => se buscará VENTA.                     |
//|  - Ruptura de un mínimo => se buscará COMPRA.                    |
//| Fase 3: rechazo en M5.                                           |
//|  - Dentro de una ventana de N velas de M5 tras la ruptura, una   |
//|    vela en contra (bajista en venta) vuelve por dentro de la     |
//|    línea => rechazo activo (no hace falta que cierre dentro).    |
//|  - Si esa vela CIERRA por fuera de la línea => rechazo fallido   |
//|    y se vuelve a esperar otro dentro de la ventana.              |
//| Fase 4: estructura en M1 (ver EstructuraM1.mqh).                 |
//|  - Al activarse el rechazo se marca la línea del tridente en M1. |
//|  - Si el rechazo falla o se cancela el permiso, se descarta.     |
//| Fase 5: Gap y entrada (ver Gap.mqh y Orden.mqh).                 |
//|  - Una vela de M1 CIERRA más allá de la línea de estructura.     |
//|  - Se busca el PRIMER Gap en M1 en la dirección de la entrada.   |
//|  - Con ambos, se coloca una orden límite en el borde del Gap     |
//|    (venta: borde inferior), SL en el borde opuesto, TP 1:2.      |
//|  - La orden se borra si el setup se cancela antes de ejecutarse. |
//|  - Al ejecutarse, el setup termina (una entrada por setup).      |
//| El permiso se cancela si:                                        |
//|  - pasan N velas de M5 sin rechazo,                              |
//|  - el precio se aleja demasiado de la línea (ruptura real),      |
//|  - el precio toca otra línea activa (reinicio),                  |
//|  - se rompe otra línea (el setup pasa a la nueva),               |
//|  - con orden pendiente: pasan las horas de caducidad (5 h).      |
//+------------------------------------------------------------------+

//====================================================================
// SECCIÓN 1: PROTECCIÓN CONTRA DOBLE INCLUSIÓN E INCLUDES
//====================================================================
#ifndef ACCEL_SETUP_MQH
#define ACCEL_SETUP_MQH

//--- #include "archivo" con comillas busca primero en la MISMA carpeta
//--- que este archivo. Con <archivo> busca en la carpeta MQL5\Include.
//--- EstructuraM1.mqh incluye a su vez Fractales.mqh y Tipos.mqh, así que
//--- con esta línea tenemos CFractales, CEstructuraM1, SNivel y los enum.
#include "EstructuraM1.mqh"
#include "Gap.mqh"     // CGapM1
#include "Orden.mqh"   // COrdenEntrada (incluye la librería estándar Trade.mqh)

//====================================================================
// SECCIÓN 2: TIPOS DE DATOS PROPIOS
//====================================================================

//--- Los estados posibles de la máquina de estados
enum ENUM_ESTADO_SETUP
  {
   SETUP_ESPERANDO_RUPTURA = 0,   // Sin permiso: esperando ruptura
   SETUP_ESPERANDO_RECHAZO = 1,   // Línea rota: esperando la vela de vuelta
   SETUP_RECHAZO           = 2,   // Vela de rechazo activa (en curso o confirmada)
   SETUP_ORDEN_PENDIENTE   = 3    // Orden límite colocada en el borde del Gap
  };

//--- ENUM_DIRECCION (compra / venta) está en Tipos.mqh

//====================================================================
// SECCIÓN 3: DECLARACIÓN DE LA CLASE
//====================================================================
class CSetupAccel
  {
private:
   //--- Configuración
   string            m_simbolo;
   string            m_prefijoObjetos;
   double            m_distanciaMaxima;            // Distancia máxima tras la línea (0 = sin límite)
   ENUM_TIMEFRAMES   m_temporalidadRechazo;        // Temporalidad de la vela de rechazo (M5)
   int               m_velasVentanaRechazo;        // Velas máximas para el rechazo (0 = sin límite)
   color             m_colorActivo;
   color             m_colorCancelado;

   //--- Estado del setup
   ENUM_ESTADO_SETUP m_estado;
   ENUM_DIRECCION    m_direccion;
   int               m_indiceNivelRoto;            // Índice de la línea rota dentro de CFractales
   SNivel            m_nivelRoto;                  // Copia de la línea rota
   datetime          m_tiempoRuptura;
   double            m_precioExtremo;              // Precio más alejado alcanzado tras la línea

   //--- Estado del rechazo
   datetime          m_aperturaPrimeraVelaVentana; // Vela de M5 que contiene la ruptura (vela 1)
   datetime          m_aperturaUltimaVelaRechazo;  // Para detectar vela nueva en M5
   int               m_numeroVelaEnVentana;        // Número de la vela de M5 en curso (1, 2, 3...)
   datetime          m_aperturaVelaRechazo;        // Apertura de la vela de rechazo
   bool              m_rechazoConfirmado;          // La vela de rechazo cerró sin salir de la línea
   int               m_intentosRechazo;            // Intentos de rechazo en este setup

   //--- Estructura M1
   //--- Un objeto de clase puede ser miembro de otra clase. Aquí el Setup
   //--- "tiene" una línea de estructura y la controla (composición).
   CEstructuraM1     m_estructura;
   bool              m_estructuraRota;             // Una vela de M1 cerró más allá de la estructura
   datetime          m_aperturaUltimaVelaM1;       // Para detectar vela nueva en M1

   //--- Gap y orden de entrada
   CGapM1            m_gap;
   COrdenEntrada     m_orden;
   CGestorRiesgo     m_gestorRiesgo;               // Calcula el lote de cada orden
   ENUM_MODO_STOP_LOSS m_modoStopLoss;
   double            m_margenStopLoss;             // Distancia extra más allá del SL base (precio)
   double            m_horasCaducidadOrden;        // Horas sin ejecutarse antes de anularla (0 = sin límite)

   //--- Métodos internos
   //--- "CFractales &niveles": recibe el objeto por referencia (&), es
   //--- decir, el MISMO objeto del EA, no una copia. En MQL5 los objetos
   //--- de clase solo pueden pasarse por referencia.
   void              ActivarPermiso(CFractales &niveles,const int indiceNivel);
   void              CancelarPermiso(const string motivo);
   bool              RevisarVelaCerrada();
   bool              DetectarRechazo(const double precioBid);
   void              MarcarRechazoFallido(const datetime aperturaVelaCerrada);
   bool              IntentarMarcarEstructura();
   bool              ProcesarEntradaM1();
   bool              ColocarOrden();
   bool              RevisarOrden();
   void              TerminarSetup(const string motivo,const bool conExito);
   void              DibujarFlechaRechazo(const color colorFlecha);
   void              ActualizarTexto(const string textoExtra,const color colorTexto);
   string            NombreObjeto(const string sufijo) const;
   string            TextoDireccion() const;
   string            TextoEtapa() const;
   //--- EnumToString(PERIOD_M5) devuelve "PERIOD_M5"; StringSubstr(texto, 7)
   //--- corta los 7 primeros caracteres ("PERIOD_") y deja "M5".
   string            NombreTemporalidad(const ENUM_TIMEFRAMES temporalidad) const
     { return StringSubstr(EnumToString(temporalidad),7); }

public:
                     CSetupAccel();
                    ~CSetupAccel() {}

   void              Configurar(const string simbolo,const string prefijoObjetos,const double distanciaMaxima,
                                const ENUM_TIMEFRAMES temporalidadRechazo,const int velasVentanaRechazo,
                                const color colorActivo,const color colorCancelado);
   void              ConfigurarEstructura(const ENUM_TIMEFRAMES temporalidad,const int velasIzquierda,
                                          const int velasDerecha,const int velasBusqueda,
                                          const color colorLinea);
   void              ConfigurarEntrada(const double tamanoMinimoGap,const color colorGap,
                                       const ENUM_MODO_STOP_LOSS modoStopLoss,const double margenStopLoss,
                                       const double ratioBeneficio,const double horasCaducidadOrden,
                                       const ulong numeroMagico,const bool enviarOrdenes,
                                       const color colorEntrada,const color colorStopLoss,
                                       const color colorTakeProfit);
   void              ConfigurarRiesgo(const ENUM_MODO_RIESGO modo,const double loteFijo,
                                      const double porcentajeRiesgo,const ENUM_BASE_RIESGO base,
                                      const double loteMaximo);
   bool              Procesar(CFractales &niveles);
   void              Limpiar();
   string            TextoEstado() const;

   //--- Consultas para las siguientes fases (M1, entrada)
   ENUM_ESTADO_SETUP Estado() const              { return m_estado; }
   bool              PermisoActivo() const       { return m_estado != SETUP_ESPERANDO_RUPTURA; }
   bool              RechazoActivo() const       { return m_estado == SETUP_RECHAZO; }
   bool              RechazoConfirmado() const   { return m_estado == SETUP_RECHAZO && m_rechazoConfirmado; }
   ENUM_DIRECCION    Direccion() const           { return m_direccion; }
   double            PrecioLinea() const         { return m_nivelRoto.precio; }
   datetime          TiempoRuptura() const       { return m_tiempoRuptura; }
   datetime          AperturaVelaRechazo() const { return m_aperturaVelaRechazo; }
   double            PrecioExtremo() const       { return m_precioExtremo; }
   bool              EstructuraMarcada() const   { return m_estructura.Marcada(); }
   double            PrecioEstructura() const    { return m_estructura.PrecioLinea(); }
   bool              OrdenPendiente() const      { return m_estado == SETUP_ORDEN_PENDIENTE; }
  };

//====================================================================
// SECCIÓN 4: CONSTRUCTOR Y CONFIGURACIÓN
//====================================================================
CSetupAccel::CSetupAccel() : m_simbolo(""),
                             m_prefijoObjetos("ACCEL_SET_"),
                             m_distanciaMaxima(0.0),
                             m_temporalidadRechazo(PERIOD_M5),
                             m_velasVentanaRechazo(5),
                             m_colorActivo(clrGold),
                             m_colorCancelado(clrDarkGray),
                             m_estado(SETUP_ESPERANDO_RUPTURA),
                             m_direccion(DIR_NINGUNA),
                             m_indiceNivelRoto(-1),
                             m_tiempoRuptura(0),
                             m_precioExtremo(0.0),
                             m_aperturaPrimeraVelaVentana(0),
                             m_aperturaUltimaVelaRechazo(0),
                             m_numeroVelaEnVentana(0),
                             m_aperturaVelaRechazo(0),
                             m_rechazoConfirmado(false),
                             m_intentosRechazo(0),
                             m_estructuraRota(false),
                             m_aperturaUltimaVelaM1(0),
                             m_modoStopLoss(SL_EXTREMO_BARRIDA),
                             m_margenStopLoss(0.0),
                             m_horasCaducidadOrden(0.0)
  {
//--- ZeroMemory pone a cero todos los campos de un struct.
//--- Los structs no se pueden inicializar en la lista de arriba.
   ZeroMemory(m_nivelRoto);
  }

//+------------------------------------------------------------------+
void CSetupAccel::Configurar(const string simbolo,const string prefijoObjetos,const double distanciaMaxima,
                             const ENUM_TIMEFRAMES temporalidadRechazo,const int velasVentanaRechazo,
                             const color colorActivo,const color colorCancelado)
  {
   m_simbolo             = simbolo;
   m_prefijoObjetos      = prefijoObjetos;
   m_distanciaMaxima     = MathMax(distanciaMaxima,0.0);
   m_temporalidadRechazo = temporalidadRechazo;
   m_velasVentanaRechazo = MathMax(velasVentanaRechazo,0);
   m_colorActivo         = colorActivo;
   m_colorCancelado      = colorCancelado;
   m_estado              = SETUP_ESPERANDO_RUPTURA;
   m_direccion           = DIR_NINGUNA;
   m_indiceNivelRoto     = -1;
  }

//+------------------------------------------------------------------+
//| Reenvía la configuración al objeto de estructura M1.             |
//| El color de "descartada" es el mismo que el de cancelado.        |
//+------------------------------------------------------------------+
void CSetupAccel::ConfigurarEstructura(const ENUM_TIMEFRAMES temporalidad,const int velasIzquierda,
                                       const int velasDerecha,const int velasBusqueda,
                                       const color colorLinea)
  {
   m_estructura.Configurar(m_simbolo,temporalidad,velasIzquierda,velasDerecha,velasBusqueda,
                           colorLinea,m_colorCancelado);
  }

//+------------------------------------------------------------------+
//| Configura el Gap y la orden. Llamar DESPUÉS de                   |
//| ConfigurarEstructura: el Gap usa la temporalidad de la estructura.|
//+------------------------------------------------------------------+
void CSetupAccel::ConfigurarEntrada(const double tamanoMinimoGap,const color colorGap,
                                    const ENUM_MODO_STOP_LOSS modoStopLoss,const double margenStopLoss,
                                    const double ratioBeneficio,const double horasCaducidadOrden,
                                    const ulong numeroMagico,const bool enviarOrdenes,
                                    const color colorEntrada,const color colorStopLoss,
                                    const color colorTakeProfit)
  {
   m_modoStopLoss         = modoStopLoss;
   m_margenStopLoss       = MathMax(margenStopLoss,0.0);
   m_horasCaducidadOrden  = MathMax(horasCaducidadOrden,0.0);
   m_gap.Configurar(m_simbolo,m_estructura.Temporalidad(),tamanoMinimoGap,colorGap,m_colorCancelado);
   m_orden.Configurar(m_simbolo,numeroMagico,ratioBeneficio,enviarOrdenes,
                      colorEntrada,colorStopLoss,colorTakeProfit,m_colorCancelado);
  }

//+------------------------------------------------------------------+
//| Reenvía la configuración de riesgo al gestor.                    |
//+------------------------------------------------------------------+
void CSetupAccel::ConfigurarRiesgo(const ENUM_MODO_RIESGO modo,const double loteFijo,
                                   const double porcentajeRiesgo,const ENUM_BASE_RIESGO base,
                                   const double loteMaximo)
  {
   m_gestorRiesgo.Configurar(m_simbolo,modo,loteFijo,porcentajeRiesgo,base,loteMaximo);
  }

//====================================================================
// SECCIÓN 5: PUNTO DE ENTRADA - PROCESAR UN TICK
//====================================================================
// Se llama en cada tick DESPUÉS de CFractales::Actualizar().
// Los pasos van en orden; varios terminan la función con "return" en
// cuanto el permiso se cancela, porque ya no tiene sentido seguir.
// Devuelve true si hubo cambios en el dibujo.

bool CSetupAccel::Procesar(CFractales &niveles)
  {
   bool hayCambios = false;

//--- PASO 1: ¿se rompió alguna línea en este tick? ------------------
   int indicesRotos[];
   const int cantidadRotos = niveles.ObtenerRupturasRecientes(indicesRotos);
   if(cantidadRotos > 0)
     {
      //--- Si se rompen varias a la vez, se toma la más alejada
      //--- (el máximo más alto o el mínimo más bajo).
      int    indiceElegido = -1;
      SNivel nivelElegido;
      ZeroMemory(nivelElegido);
      for(int posicion = 0; posicion < cantidadRotos; posicion++)
        {
         SNivel candidato;
         if(!niveles.ObtenerNivel(indicesRotos[posicion],candidato))
            continue;
         const bool estaMasLejos = (candidato.tipo == NIVEL_MAXIMO) ? (candidato.precio > nivelElegido.precio)
                                                                     : (candidato.precio < nivelElegido.precio);
         if(indiceElegido < 0 || (candidato.tipo == nivelElegido.tipo && estaMasLejos))
           {
            indiceElegido = indicesRotos[posicion];
            nivelElegido  = candidato;
           }
        }
      if(indiceElegido >= 0)
        {
         //--- Si ya había un permiso, se cancela y se pasa a la nueva línea
         if(PermisoActivo())
            CancelarPermiso("reinicio: se rompió otra línea");
         ActivarPermiso(niveles,indiceElegido);
         hayCambios = true;
        }
     }

//--- CONTROL: sin permiso no hay nada más que revisar
   if(!PermisoActivo())
      return(hayCambios);

//--- RECUPERACIÓN DE DATOS: precio actual
   const double precioBid = SymbolInfoDouble(m_simbolo,SYMBOL_BID);
   if(precioBid <= 0.0)
      return(hayCambios);

//--- PASO 2: seguimiento del precio más alejado tras la línea --------
//--- En venta (se rompió un máximo) interesa el precio más ALTO alcanzado.
   m_precioExtremo = (m_direccion == DIR_VENTA) ? MathMax(m_precioExtremo,precioBid)
                                                : MathMin(m_precioExtremo,precioBid);

//--- PASO 3 - CONTROL: ruptura demasiado lejos => es una ruptura real,
//--- no una barrida de liquidez. MathAbs = valor absoluto.
   const double distanciaRecorrida = MathAbs(m_precioExtremo - m_nivelRoto.precio);
   if(m_distanciaMaxima > 0.0 && distanciaRecorrida > m_distanciaMaxima)
     {
      CancelarPermiso(StringFormat("invalidado: se alejó %.1f de la línea",distanciaRecorrida));
      return(true);
     }

//--- PASO 4 - CONTROL: el precio toca otra línea activa => reinicio --
   const int totalNiveles = niveles.TotalNiveles();
   for(int indiceNivel = 0; indiceNivel < totalNiveles; indiceNivel++)
     {
      if(indiceNivel == m_indiceNivelRoto)
         continue;   // La propia línea rota no cuenta
      SNivel otroNivel;
      if(!niveles.ObtenerNivel(indiceNivel,otroNivel) || otroNivel.roto)
         continue;   // Las líneas ya rotas tampoco
      const bool tocaOtraLinea = (otroNivel.tipo == NIVEL_MAXIMO) ? (precioBid >= otroNivel.precio)
                                                                   : (precioBid <= otroNivel.precio);
      if(tocaOtraLinea)
        {
         const int digitosSimbolo = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
         CancelarPermiso(StringFormat("reinicio: tocó otra línea de H1 (%s)",
                                      DoubleToString(otroNivel.precio,digitosSimbolo)));
         return(true);
        }
     }

//--- PASO 5: cierre de velas de M5 (confirma o falla el rechazo, ------
//---         y controla que no se agote la ventana)
   if(RevisarVelaCerrada())
      hayCambios = true;
   if(!PermisoActivo())
      return(true);   // Se canceló por ventana agotada

//--- PASO 6: ¿la vela en curso es una vela de rechazo? ---------------
   if(m_estado == SETUP_ESPERANDO_RECHAZO && DetectarRechazo(precioBid))
      hayCambios = true;

//--- PASO 7: con el rechazo activo, marcar la estructura en M1 --------
//--- Si al activarse el rechazo no había tridente válido, se reintenta
//--- aquí en cada vela nueva de M1.
   if(m_estado == SETUP_RECHAZO && !m_estructura.Marcada() && IntentarMarcarEstructura())
      hayCambios = true;

//--- PASO 8: con la estructura marcada, buscar ruptura + Gap y colocar
//---         la orden (una vez por vela de M1)
   if(m_estado == SETUP_RECHAZO && m_estructura.Marcada() && ProcesarEntradaM1())
      hayCambios = true;

//--- PASO 9: con la orden colocada, vigilarla ---------------------------
   if(m_estado == SETUP_ORDEN_PENDIENTE && RevisarOrden())
      hayCambios = true;

   return(hayCambios);
  }

//====================================================================
// SECCIÓN 6: RECHAZO EN M5
//====================================================================

//+------------------------------------------------------------------+
//| Se ejecuta una vez por cada vela nueva de M5.                    |
//| Revisa la vela que acaba de cerrar (desplazamiento 1).           |
//+------------------------------------------------------------------+
bool CSetupAccel::RevisarVelaCerrada()
  {
//--- DETECCIÓN DE VELA NUEVA (misma técnica que en Fractales.mqh)
   const datetime aperturaVelaActual = iTime(m_simbolo,m_temporalidadRechazo,0);
   if(aperturaVelaActual == 0 || aperturaVelaActual == m_aperturaUltimaVelaRechazo)
      return(false);
   m_aperturaUltimaVelaRechazo = aperturaVelaActual;

//--- Bars(símbolo, temporalidad, desde, hasta) cuenta las velas que hay
//--- entre dos fechas. Se usa en lugar de restar horas porque así los
//--- fines de semana y los huecos de mercado no afectan a la cuenta.
   m_numeroVelaEnVentana = Bars(m_simbolo,m_temporalidadRechazo,m_aperturaPrimeraVelaVentana,aperturaVelaActual);

//--- RECUPERACIÓN DE DATOS: la vela que acaba de cerrar
   const datetime aperturaVelaCerrada = iTime(m_simbolo,m_temporalidadRechazo,1);
   const double   cierreVelaCerrada   = iClose(m_simbolo,m_temporalidadRechazo,1);

//--- CONTROL: datos válidos y vela posterior a la ruptura
   if(aperturaVelaCerrada == 0 || cierreVelaCerrada <= 0.0 || aperturaVelaCerrada < m_aperturaPrimeraVelaVentana)
      return(false);

   bool hayCambios = false;

//--- ¿Cerró por fuera de la línea? En venta = por encima.
//--- Un cierre exactamente en la línea NO cuenta como "por fuera".
   const bool cerroPorFuera = (m_direccion == DIR_VENTA) ? (cierreVelaCerrada > m_nivelRoto.precio)
                                                         : (cierreVelaCerrada < m_nivelRoto.precio);

//--- CONTROL: confirmar o hacer fallar el rechazo en curso
   if(m_estado == SETUP_RECHAZO)
     {
      if(cerroPorFuera)
        {
         MarcarRechazoFallido(aperturaVelaCerrada);
         hayCambios = true;
        }
      else
         if(!m_rechazoConfirmado && aperturaVelaCerrada == m_aperturaVelaRechazo)
           {
            m_rechazoConfirmado = true;
            //--- PrintFormat escribe en la pestaña "Expertos" (o "Diario"
            //--- en el probador). Muy útil para depurar.
            PrintFormat("Accel: rechazo %s CONFIRMADO (cierre %s dentro de la línea)",
                        NombreTemporalidad(m_temporalidadRechazo),
                        DoubleToString(cierreVelaCerrada,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)));
            ActualizarTexto("",m_colorActivo);
            hayCambios = true;
           }
     }

//--- CONTROL: ventana agotada sin rechazo.
//--- m_numeroVelaEnVentana es la vela que acaba de EMPEZAR, así que las
//--- velas ya cerradas son m_numeroVelaEnVentana - 1.
   const int velasCerradasEnVentana = m_numeroVelaEnVentana - 1;
   if(m_estado == SETUP_ESPERANDO_RECHAZO && m_velasVentanaRechazo > 0 &&
      velasCerradasEnVentana >= m_velasVentanaRechazo)
     {
      CancelarPermiso(StringFormat("sin rechazo en %d velas de %s",m_velasVentanaRechazo,
                                   NombreTemporalidad(m_temporalidadRechazo)));
      return(true);
     }

//--- Actualiza el contador "vela X/5" del texto en la gráfica
   if(m_estado == SETUP_ESPERANDO_RECHAZO)
     {
      ActualizarTexto("",m_colorActivo);
      hayCambios = true;
     }
   return(hayCambios);
  }

//+------------------------------------------------------------------+
//| Vela de vuelta: en venta, el precio está por debajo de la línea  |
//| y por debajo de la apertura de la vela (vela bajista).           |
//| No hace falta que cierre dentro: solo que no cierre por fuera    |
//| (eso lo controla RevisarVelaCerrada al cerrar la vela).          |
//+------------------------------------------------------------------+
bool CSetupAccel::DetectarRechazo(const double precioBid)
  {
//--- CONTROL: la vela en curso debe estar dentro de la ventana
   if(m_velasVentanaRechazo > 0 && m_numeroVelaEnVentana > m_velasVentanaRechazo)
      return(false);

//--- RECUPERACIÓN DE DATOS: vela de M5 en curso
//--- iOpen(símbolo, temporalidad, desplazamiento) = precio de apertura
   const datetime aperturaVelaActual       = iTime(m_simbolo,m_temporalidadRechazo,0);
   const double   precioAperturaVelaActual = iOpen(m_simbolo,m_temporalidadRechazo,0);
   if(aperturaVelaActual == 0 || precioAperturaVelaActual <= 0.0)
      return(false);

//--- CONTROL: ¿vuelve por dentro de la línea y es una vela en contra?
   const bool vuelvePorDentro = (m_direccion == DIR_VENTA)
                                ? (precioBid < m_nivelRoto.precio && precioBid < precioAperturaVelaActual)
                                : (precioBid > m_nivelRoto.precio && precioBid > precioAperturaVelaActual);
   if(!vuelvePorDentro)
      return(false);

//--- CAMBIO DE ESTADO: rechazo activo
   m_estado              = SETUP_RECHAZO;
   m_aperturaVelaRechazo = aperturaVelaActual;
   m_rechazoConfirmado   = false;
   m_intentosRechazo++;

   PrintFormat("Accel: RECHAZO %s activo (vela %d de %s, precio %s %s la línea)",
               NombreTemporalidad(m_temporalidadRechazo),m_numeroVelaEnVentana,
               m_velasVentanaRechazo > 0 ? IntegerToString(m_velasVentanaRechazo) : "sin límite",
               DoubleToString(precioBid,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)),
               m_direccion == DIR_VENTA ? "por debajo de" : "por encima de");
   DibujarFlechaRechazo(m_colorActivo);

//--- Nueva línea de estructura para este intento de rechazo.
//--- m_aperturaUltimaVelaM1 = vela actual de M1: así solo cuentan los
//--- cierres de M1 POSTERIORES a la activación del rechazo.
   m_estructura.Reiniciar();
   m_gap.Reiniciar();
   m_estructuraRota       = false;
   m_aperturaUltimaVelaM1 = iTime(m_simbolo,m_estructura.Temporalidad(),0);
   IntentarMarcarEstructura();

   ActualizarTexto("",m_colorActivo);
   return(true);
  }

//+------------------------------------------------------------------+
//| Pide a CEstructuraM1 que marque la línea entre el precio y la    |
//| línea de H1 rota. Devuelve true si la marcó.                     |
//+------------------------------------------------------------------+
bool CSetupAccel::IntentarMarcarEstructura()
  {
//--- Nombre base: prefijo del setup + número de intento, para que cada
//--- intento de rechazo tenga su propia línea y se borre con el setup.
   const string nombreBase = NombreObjeto("EST" + IntegerToString(m_intentosRechazo));
   if(!m_estructura.IntentarMarcar(m_direccion,m_nivelRoto.precio,nombreBase))
      return(false);

   PrintFormat("Accel: estructura %s marcada en %s (tridente de %s)",
               NombreTemporalidad(m_estructura.Temporalidad()),
               DoubleToString(m_estructura.PrecioLinea(),(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)),
               TimeToString(m_estructura.TiempoTridente(),TIME_DATE | TIME_MINUTES));
   ActualizarTexto("",m_colorActivo);
   return(true);
  }

//+------------------------------------------------------------------+
//| La vela de rechazo (o una posterior) cerró por fuera de la línea.|
//| Se vuelve a esperar otro rechazo mientras quede ventana.         |
//+------------------------------------------------------------------+
void CSetupAccel::MarcarRechazoFallido(const datetime aperturaVelaCerrada)
  {
   PrintFormat("Accel: rechazo fallido (la vela de %s cerró por %s de la línea)",
               TimeToString(aperturaVelaCerrada,TIME_DATE | TIME_MINUTES),
               m_direccion == DIR_VENTA ? "encima" : "debajo");
   DibujarFlechaRechazo(m_colorCancelado);
   m_estructura.Descartar();   // La estructura de este intento ya no vale
   m_gap.Descartar();
   m_estructuraRota = false;

//--- CAMBIO DE ESTADO: de vuelta a esperar un rechazo
   m_estado            = SETUP_ESPERANDO_RECHAZO;
   m_rechazoConfirmado = false;
   ActualizarTexto("",m_colorActivo);
  }

//====================================================================
// SECCIÓN 7: ACTIVAR Y CANCELAR EL PERMISO
//====================================================================

//+------------------------------------------------------------------+
//| Se rompió una línea en vivo: arranca el setup.                   |
//+------------------------------------------------------------------+
void CSetupAccel::ActivarPermiso(CFractales &niveles,const int indiceNivel)
  {
   if(!niveles.ObtenerNivel(indiceNivel,m_nivelRoto))
      return;

//--- CAMBIO DE ESTADO: permiso activo, esperando el rechazo
   m_indiceNivelRoto     = indiceNivel;
   m_estado              = SETUP_ESPERANDO_RECHAZO;
   m_direccion           = (m_nivelRoto.tipo == NIVEL_MAXIMO) ? DIR_VENTA : DIR_COMPRA;
   m_tiempoRuptura       = m_nivelRoto.tiempoRuptura;
   m_aperturaVelaRechazo = 0;
   m_rechazoConfirmado   = false;
   m_intentosRechazo     = 0;
   m_estructura.Reiniciar();
   m_gap.Reiniciar();
   m_estructuraRota      = false;

//--- VENTANA DE RECHAZO ---------------------------------------------
//--- iBarShift(símbolo, temporalidad, hora, exacto) devuelve el
//--- desplazamiento de la vela que contiene esa hora (-1 si no la encuentra).
//--- Esa vela es la "vela 1" de la ventana.
   const int desplazamientoVelaRuptura = iBarShift(m_simbolo,m_temporalidadRechazo,m_tiempoRuptura,false);
   m_aperturaPrimeraVelaVentana = (desplazamientoVelaRuptura >= 0)
                                  ? iTime(m_simbolo,m_temporalidadRechazo,desplazamientoVelaRuptura)
                                  : m_tiempoRuptura;
   m_aperturaUltimaVelaRechazo  = iTime(m_simbolo,m_temporalidadRechazo,0);
   m_numeroVelaEnVentana        = Bars(m_simbolo,m_temporalidadRechazo,
                                       m_aperturaPrimeraVelaVentana,m_aperturaUltimaVelaRechazo);

//--- PRECIO EXTREMO INICIAL -------------------------------------------
//--- En modo cierre, la mecha de la vela que confirmó la ruptura pudo ir
//--- más lejos que el precio actual. Se revisan las velas de M1 desde la
//--- apertura de esa vela para no perder ese extremo.
   m_precioExtremo = SymbolInfoDouble(m_simbolo,SYMBOL_BID);
   const datetime inicioBusqueda = (niveles.ModoRuptura() == RUPTURA_CIERRE)
                                   ? m_tiempoRuptura - PeriodSeconds(niveles.TemporalidadRuptura())
                                   : m_tiempoRuptura;
   if(inicioBusqueda < TimeCurrent())
     {
      //--- RECUPERACIÓN DE DATOS: CopyHigh/CopyLow copian solo los máximos
      //--- o los mínimos de un rango de velas, más ligero que CopyRates.
      double preciosM1[];
      const int cantidadCopiada = (m_direccion == DIR_VENTA)
                                  ? CopyHigh(m_simbolo,PERIOD_M1,inicioBusqueda,TimeCurrent(),preciosM1)
                                  : CopyLow(m_simbolo,PERIOD_M1,inicioBusqueda,TimeCurrent(),preciosM1);
      for(int indiceVela = 0; indiceVela < cantidadCopiada; indiceVela++)
         m_precioExtremo = (m_direccion == DIR_VENTA) ? MathMax(m_precioExtremo,preciosM1[indiceVela])
                                                      : MathMin(m_precioExtremo,preciosM1[indiceVela]);
     }

   PrintFormat("Accel: RUPTURA de %s %s => permiso activo, se busca %s",
               m_nivelRoto.tipo == NIVEL_MAXIMO ? "máximo" : "mínimo",
               DoubleToString(m_nivelRoto.precio,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)),
               m_direccion == DIR_VENTA ? "VENTA" : "COMPRA");

//--- DIBUJO -----------------------------------------------------------
//--- 1) La línea rota, resaltada (gruesa y dorada)
//--- 2) Una línea discontinua desde la ruptura hacia la derecha = permiso activo
//--- 3) Un texto con el estado del setup
   const string nombreResalte = NombreObjeto("RES");
   const string nombreZona    = NombreObjeto("ZONA");
   const string nombreTexto   = NombreObjeto("TXT");

   ObjectCreate(0,nombreResalte,OBJ_TREND,0,m_nivelRoto.tiempoFractal,m_nivelRoto.precio,
                m_tiempoRuptura,m_nivelRoto.precio);
   ObjectSetInteger(0,nombreResalte,OBJPROP_COLOR,m_colorActivo);
   ObjectSetInteger(0,nombreResalte,OBJPROP_WIDTH,3);
   ObjectSetInteger(0,nombreResalte,OBJPROP_RAY_RIGHT,false);

   ObjectCreate(0,nombreZona,OBJ_TREND,0,m_tiempoRuptura,m_nivelRoto.precio,
                m_tiempoRuptura + PeriodSeconds(PERIOD_M1),m_nivelRoto.precio);
   ObjectSetInteger(0,nombreZona,OBJPROP_COLOR,m_colorActivo);
   ObjectSetInteger(0,nombreZona,OBJPROP_STYLE,STYLE_DASH);
   ObjectSetInteger(0,nombreZona,OBJPROP_WIDTH,1);
   ObjectSetInteger(0,nombreZona,OBJPROP_RAY_RIGHT,true);

   ObjectCreate(0,nombreTexto,OBJ_TEXT,0,m_tiempoRuptura,m_nivelRoto.precio);
   ObjectSetInteger(0,nombreTexto,OBJPROP_FONTSIZE,8);
//--- En venta el texto va por encima de la línea; en compra, por debajo
   ObjectSetInteger(0,nombreTexto,OBJPROP_ANCHOR,m_direccion == DIR_VENTA ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
   ActualizarTexto("",m_colorActivo);

//--- Propiedades comunes a los tres objetos: se guardan sus nombres en un
//--- array para no repetir las mismas dos líneas tres veces.
   string nombresObjetos[3];
   nombresObjetos[0] = nombreResalte;
   nombresObjetos[1] = nombreZona;
   nombresObjetos[2] = nombreTexto;
   for(int posicion = 0; posicion < 3; posicion++)
     {
      ObjectSetInteger(0,nombresObjetos[posicion],OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,nombresObjetos[posicion],OBJPROP_HIDDEN,true);
     }
  }

//+------------------------------------------------------------------+
//| Cancela el setup: borra la orden si la hay, deja todo en gris.   |
//+------------------------------------------------------------------+
void CSetupAccel::CancelarPermiso(const string motivo)
  {
   TerminarSetup(motivo,false);
  }

//+------------------------------------------------------------------+
//| Cierra el setup y vuelve al estado inicial.                      |
//|  conExito = true:  la entrada se activó; el dibujo conserva color.|
//|  conExito = false: cancelación; la orden se borra, todo en gris. |
//+------------------------------------------------------------------+
void CSetupAccel::TerminarSetup(const string motivo,const bool conExito)
  {
   PrintFormat("Accel: setup %s (%s)",conExito ? "terminado" : "cancelado",motivo);

   const string nombreResalte = NombreObjeto("RES");
   const string nombreZona    = NombreObjeto("ZONA");
   const color  colorFinal    = conExito ? m_colorActivo : m_colorCancelado;

//--- DIBUJO: la zona del permiso termina en el momento actual
   ObjectSetInteger(0,nombreResalte,OBJPROP_COLOR,colorFinal);
   ObjectMove(0,nombreZona,1,TimeCurrent(),m_nivelRoto.precio);
   ObjectSetInteger(0,nombreZona,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,nombreZona,OBJPROP_COLOR,colorFinal);
   ActualizarTexto(motivo,colorFinal);

   if(conExito)
     {
      m_estructura.Cerrar();
      m_gap.Cerrar();
     }
   else
     {
      m_orden.Cancelar(motivo);   // Anula la orden pendiente (si existe) y escribe el motivo
      m_estructura.Descartar();
      m_gap.Descartar();
     }

//--- CAMBIO DE ESTADO: vuelta al inicio
   m_estado          = SETUP_ESPERANDO_RUPTURA;
   m_direccion       = DIR_NINGUNA;
   m_indiceNivelRoto = -1;
   m_estructuraRota  = false;
  }

//====================================================================
// SECCIÓN 7B: RUPTURA DE ESTRUCTURA, GAP Y ORDEN
//====================================================================

//+------------------------------------------------------------------+
//| Se ejecuta una vez por vela nueva de M1 mientras el rechazo está |
//| activo y la estructura marcada.                                  |
//|  1) ¿La vela que cerró rompió la estructura? (cierre más allá)   |
//|  2) Con la estructura rota, ¿hay Gap?                            |
//|  3) Con ambos, se coloca la orden en el borde del Gap.           |
//| Devuelve true si hubo cambios en el dibujo.                      |
//+------------------------------------------------------------------+
bool CSetupAccel::ProcesarEntradaM1()
  {
   const ENUM_TIMEFRAMES temporalidadM1 = m_estructura.Temporalidad();

//--- DETECCIÓN DE VELA NUEVA
   const datetime aperturaVelaActual = iTime(m_simbolo,temporalidadM1,0);
   if(aperturaVelaActual == 0 || aperturaVelaActual == m_aperturaUltimaVelaM1)
      return(false);
   m_aperturaUltimaVelaM1 = aperturaVelaActual;

   bool hayCambios = false;
   const int digitosSimbolo = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);

//--- 1) RUPTURA DE LA ESTRUCTURA ----------------------------------------
   if(!m_estructuraRota)
     {
      const double cierreVelaCerrada = iClose(m_simbolo,temporalidadM1,1);
      if(cierreVelaCerrada <= 0.0)
         return(false);

      //--- En venta: la vela debe CERRAR por debajo del piso de M1
      const bool cerroMasAlla = (m_direccion == DIR_VENTA) ? (cierreVelaCerrada < m_estructura.PrecioLinea())
                                                           : (cierreVelaCerrada > m_estructura.PrecioLinea());
      if(!cerroMasAlla)
         return(false);

      m_estructuraRota = true;
      PrintFormat("Accel: estructura %s ROTA (cierre %s %s de %s)",
                  NombreTemporalidad(temporalidadM1),DoubleToString(cierreVelaCerrada,digitosSimbolo),
                  m_direccion == DIR_VENTA ? "por debajo" : "por encima",
                  DoubleToString(m_estructura.PrecioLinea(),digitosSimbolo));
      ActualizarTexto("",m_colorActivo);
      hayCambios = true;
     }

//--- 2) GAP --------------------------------------------------------------
//--- Se usa el PRIMER Gap formado desde la vela de rechazo de M5.
//--- El orden no importa: si el Gap se formó antes del cierre por debajo
//--- de la estructura, aquí se encuentra igual (si sigue sin tocarse).
   if(!m_gap.Encontrado())
     {
      const string nombreBase = NombreObjeto("GAP" + IntegerToString(m_intentosRechazo));
      if(!m_gap.Buscar(m_direccion,m_aperturaVelaRechazo,nombreBase))
        {
         if(hayCambios)
            return(true);
         return(false);   // Sin Gap todavía: se reintenta en la próxima vela de M1
        }
      PrintFormat("Accel: GAP encontrado %s - %s (entrada en %s)",
                  DoubleToString(m_gap.PrecioInferior(),digitosSimbolo),
                  DoubleToString(m_gap.PrecioSuperior(),digitosSimbolo),
                  DoubleToString(m_gap.PrecioBordeEntrada(),digitosSimbolo));
     }

//--- 3) ORDEN --------------------------------------------------------------
   if(!ColocarOrden())
     {
      //--- No se pudo colocar (p. ej. el precio ya volvió al borde): se descarta
      //--- este Gap para buscar otro en la próxima vela.
      m_gap.Descartar();
     }
   return(true);
  }

//+------------------------------------------------------------------+
//| Calcula el Stop Loss y pide a COrdenEntrada que coloque la orden.|
//+------------------------------------------------------------------+
bool CSetupAccel::ColocarOrden()
  {
   const bool esVenta = (m_direccion == DIR_VENTA);

//--- STOP LOSS -----------------------------------------------------------
//--- Base según el modo elegido + margen extra, siempre del lado "malo":
//--- por encima en venta, por debajo en compra.
   double precioStopLoss;
   if(m_modoStopLoss == SL_EXTREMO_BARRIDA)
      precioStopLoss = esVenta ? m_precioExtremo + m_margenStopLoss : m_precioExtremo - m_margenStopLoss;
   else   // SL_BORDE_GAP: el borde opuesto al de entrada
      precioStopLoss = esVenta ? m_gap.PrecioBordeOpuesto() + m_margenStopLoss
                               : m_gap.PrecioBordeOpuesto() - m_margenStopLoss;

   const string nombreBase = NombreObjeto("ORD" + IntegerToString(m_intentosRechazo));
   if(!m_orden.Colocar(m_direccion,m_gap.PrecioBordeEntrada(),precioStopLoss,m_gestorRiesgo,nombreBase))
      return(false);

//--- CAMBIO DE ESTADO: orden colocada
   m_estado = SETUP_ORDEN_PENDIENTE;
   ActualizarTexto("",m_colorActivo);
   return(true);
  }

//+------------------------------------------------------------------+
//| Vigila la orden pendiente en cada tick.                          |
//+------------------------------------------------------------------+
bool CSetupAccel::RevisarOrden()
  {
   const ENUM_RESULTADO_ORDEN resultado = m_orden.Revisar();

   if(resultado == ORDEN_EJECUTADA)
     {
      TerminarSetup(StringFormat("ENTRADA ACTIVADA en %s",
                                 DoubleToString(m_orden.PrecioEntrada(),(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS))),
                    true);
      return(true);
     }
   if(resultado == ORDEN_CANCELADA)
     {
      CancelarPermiso("la orden desapareció sin ejecutarse");
      return(true);
     }

//--- CONTROL: caducidad por tiempo desde que se colocó la orden.
//--- Restar dos datetime da los segundos entre ellos; 3600 s = 1 hora.
   if(m_horasCaducidadOrden > 0.0)
     {
      const long segundosTranscurridos = (long)(TimeCurrent() - m_orden.TiempoColocacion());
      const long segundosCaducidad     = (long)(m_horasCaducidadOrden * 3600.0);
      if(segundosTranscurridos >= segundosCaducidad)
        {
         CancelarPermiso(StringFormat("caducada: pasaron %.1f horas sin activarse",m_horasCaducidadOrden));
         return(true);
        }
     }
   return(false);
  }

//====================================================================
// SECCIÓN 8: DIBUJO Y TEXTOS
//====================================================================

//+------------------------------------------------------------------+
//| Flecha sobre la línea en la vela de rechazo.                     |
//| Wingdings: 234 = flecha abajo (venta), 233 = flecha arriba.      |
//+------------------------------------------------------------------+
void CSetupAccel::DibujarFlechaRechazo(const color colorFlecha)
  {
//--- El número de intento va en el nombre: cada intento tiene su flecha
   const string nombreFlecha = NombreObjeto("RCH" + IntegerToString(m_intentosRechazo));
   if(ObjectFind(0,nombreFlecha) < 0)
     {
      ObjectCreate(0,nombreFlecha,OBJ_ARROW,0,m_aperturaVelaRechazo,m_nivelRoto.precio);
      ObjectSetInteger(0,nombreFlecha,OBJPROP_ARROWCODE,m_direccion == DIR_VENTA ? 234 : 233);
      ObjectSetInteger(0,nombreFlecha,OBJPROP_ANCHOR,m_direccion == DIR_VENTA ? ANCHOR_BOTTOM : ANCHOR_TOP);
      ObjectSetInteger(0,nombreFlecha,OBJPROP_WIDTH,2);
      ObjectSetInteger(0,nombreFlecha,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,nombreFlecha,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,nombreFlecha,OBJPROP_COLOR,colorFlecha);
//--- %d en StringFormat = número entero
   ObjectSetString(0,nombreFlecha,OBJPROP_TOOLTIP,
                   StringFormat("Rechazo %s #%d - vela %s",NombreTemporalidad(m_temporalidadRechazo),
                                m_intentosRechazo,TimeToString(m_aperturaVelaRechazo,TIME_DATE | TIME_MINUTES)));
  }

//+------------------------------------------------------------------+
//| Texto en la gráfica: "dirección | etapa" o "dirección | motivo". |
//+------------------------------------------------------------------+
void CSetupAccel::ActualizarTexto(const string textoExtra,const color colorTexto)
  {
   const string nombreTexto = NombreObjeto("TXT");
   const string textoFinal  = (textoExtra != "") ? textoExtra : TextoEtapa();
   ObjectSetString(0,nombreTexto,OBJPROP_TEXT,TextoDireccion() + " | " + textoFinal);
   ObjectSetInteger(0,nombreTexto,OBJPROP_COLOR,colorTexto);
  }

//+------------------------------------------------------------------+
//| Los objetos de un setup llevan la hora de la ruptura en el       |
//| nombre, así cada setup tiene sus propios objetos.                |
//+------------------------------------------------------------------+
string CSetupAccel::NombreObjeto(const string sufijo) const
  {
   return(m_prefijoObjetos + IntegerToString((long)m_tiempoRuptura) + "_" + sufijo);
  }

//+------------------------------------------------------------------+
string CSetupAccel::TextoDireccion() const
  {
   return(m_direccion == DIR_VENTA ? "RUPTURA ARRIBA - busca VENTA" : "RUPTURA ABAJO - busca COMPRA");
  }

//+------------------------------------------------------------------+
//| switch: elige un bloque según el valor de una variable.          |
//| Cada "case" es un valor posible; "default" es para el resto.     |
//| Aquí cada case termina con return, así que no hace falta "break".|
//+------------------------------------------------------------------+
string CSetupAccel::TextoEtapa() const
  {
   const string temporalidad = NombreTemporalidad(m_temporalidadRechazo);
   switch(m_estado)
     {
      case SETUP_ESPERANDO_RECHAZO:
         return(m_velasVentanaRechazo > 0
                ? StringFormat("esperando rechazo %s (vela %d/%d)",temporalidad,m_numeroVelaEnVentana,m_velasVentanaRechazo)
                : StringFormat("esperando rechazo %s",temporalidad));
      case SETUP_RECHAZO:
        {
         //--- Las llaves {} dentro de un case permiten declarar variables locales
         const string textoRechazo = m_rechazoConfirmado ? StringFormat("rechazo %s confirmado",temporalidad)
                                                         : StringFormat("rechazo %s en curso",temporalidad);
         const string temporalidadEstructura = NombreTemporalidad(m_estructura.Temporalidad());
         const string textoEstructura = m_estructura.Marcada()
                                        ? StringFormat("estructura %s en %s",temporalidadEstructura,
                                                       DoubleToString(m_estructura.PrecioLinea(),
                                                                      (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)))
                                        : StringFormat("buscando estructura %s",temporalidadEstructura);
         string textoEntrada = "";
         if(m_estructuraRota)
            textoEntrada = m_gap.Encontrado() ? " | gap encontrado" : " | estructura rota, buscando gap";
         return(textoRechazo + " | " + textoEstructura + textoEntrada);
        }
      case SETUP_ORDEN_PENDIENTE:
        {
         const int digitosSimbolo = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
         return(StringFormat("%s en %s (borde del gap) | SL %s | TP %s",
                             m_direccion == DIR_VENTA ? "SELL LIMIT" : "BUY LIMIT",
                             DoubleToString(m_orden.PrecioEntrada(),digitosSimbolo),
                             DoubleToString(m_orden.PrecioStopLoss(),digitosSimbolo),
                             DoubleToString(m_orden.PrecioTakeProfit(),digitosSimbolo)));
        }
      default:
         return("");
     }
  }

//====================================================================
// SECCIÓN 9: CONSULTAS Y LIMPIEZA
//====================================================================

//+------------------------------------------------------------------+
//| Texto para la esquina superior izquierda de la gráfica.          |
//+------------------------------------------------------------------+
string CSetupAccel::TextoEstado() const
  {
   if(!PermisoActivo())
      return("Esperando ruptura de una línea");
   const int digitosSimbolo = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
   return(StringFormat("PERMISO ACTIVO: busca %s | línea %s rota %s | extremo %s | %s",
                       m_direccion == DIR_VENTA ? "VENTA" : "COMPRA",
                       DoubleToString(m_nivelRoto.precio,digitosSimbolo),
                       TimeToString(m_tiempoRuptura,TIME_DATE | TIME_MINUTES),
                       DoubleToString(m_precioExtremo,digitosSimbolo),
                       TextoEtapa()));
  }

//+------------------------------------------------------------------+
void CSetupAccel::Limpiar()
  {
//--- Si se quita el EA con una orden pendiente, se borra del broker:
//--- el estado del setup se pierde y nadie la vigilaría.
   m_orden.Cancelar("se quitó el EA de la gráfica");
   ObjectsDeleteAll(0,m_prefijoObjetos);
   m_estructura.Reiniciar();
   m_gap.Reiniciar();
   m_estructuraRota  = false;
   m_estado          = SETUP_ESPERANDO_RUPTURA;
   m_direccion       = DIR_NINGUNA;
   m_indiceNivelRoto = -1;
  }

#endif // ACCEL_SETUP_MQH
//+------------------------------------------------------------------+
