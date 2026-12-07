//+------------------------------------------------------------------+
//|                                                        Setup.mqh |
//|                      Estrategia Accel - Máquina de estados       |
//+------------------------------------------------------------------+
//| Fase 2: ruptura de una línea de liquidez => permiso de trading.  |
//|  - Ruptura de un máximo  => se buscará VENTA.                    |
//|  - Ruptura de un mínimo  => se buscará COMPRA.                   |
//| El permiso se cancela si:                                        |
//|  - el precio se aleja demasiado de la línea (ruptura real),      |
//|  - el precio toca otra línea activa (reinicio),                  |
//|  - se rompe otra línea (el setup pasa a la nueva).               |
//+------------------------------------------------------------------+
#ifndef ACCEL_SETUP_MQH
#define ACCEL_SETUP_MQH

#include "Fractales.mqh"

enum ENUM_ESTADO_SETUP
  {
   SETUP_ESPERANDO_RUPTURA = 0,   // Sin permiso: esperando ruptura
   SETUP_RUPTURA           = 1    // Permiso de trading activo
  };

enum ENUM_DIRECCION
  {
   DIR_NINGUNA =  0,
   DIR_COMPRA  =  1,
   DIR_VENTA   = -1
  };

//+------------------------------------------------------------------+
class CSetupAccel
  {
private:
   string            m_simbolo;
   string            m_prefijo;
   double            m_distMax;          // Distancia máxima tras la línea (0 = sin límite)
   color             m_colorActivo;
   color             m_colorFin;

   ENUM_ESTADO_SETUP m_estado;
   ENUM_DIRECCION    m_dir;
   int               m_idxNivel;         // Índice de la línea rota en CFractales
   SNivel            m_nivel;            // Copia de la línea rota
   datetime          m_tiempoRuptura;
   double            m_extremo;          // Precio más alejado alcanzado tras la línea

   void              Activar(CFractales &niveles,const int idx);
   void              Cancelar(const string motivo);
   string            Nombre(const string sufijo) const;
   string            TextoSetup() const;

public:
                     CSetupAccel();
                    ~CSetupAccel() {}

   void              Configurar(const string simbolo,const string prefijo,const double distMax,
                                const color colorActivo,const color colorFin);
   bool              Procesar(CFractales &niveles);
   void              Limpiar();
   string            Estado() const;

   //--- Para las siguientes fases
   bool              PermisoActivo() const { return m_estado == SETUP_RUPTURA; }
   ENUM_DIRECCION    Direccion() const     { return m_dir; }
   double            PrecioLinea() const   { return m_nivel.precio; }
   datetime          TiempoRuptura() const { return m_tiempoRuptura; }
   double            Extremo() const       { return m_extremo; }
  };

//+------------------------------------------------------------------+
CSetupAccel::CSetupAccel() : m_simbolo(""),
                             m_prefijo("ACCEL_SET_"),
                             m_distMax(0.0),
                             m_colorActivo(clrGold),
                             m_colorFin(clrDarkGray),
                             m_estado(SETUP_ESPERANDO_RUPTURA),
                             m_dir(DIR_NINGUNA),
                             m_idxNivel(-1),
                             m_tiempoRuptura(0),
                             m_extremo(0.0)
  {
   ZeroMemory(m_nivel);
  }

//+------------------------------------------------------------------+
void CSetupAccel::Configurar(const string simbolo,const string prefijo,const double distMax,
                             const color colorActivo,const color colorFin)
  {
   m_simbolo     = simbolo;
   m_prefijo     = prefijo;
   m_distMax     = MathMax(distMax,0.0);
   m_colorActivo = colorActivo;
   m_colorFin    = colorFin;
   m_estado      = SETUP_ESPERANDO_RUPTURA;
   m_dir         = DIR_NINGUNA;
   m_idxNivel    = -1;
  }

//+------------------------------------------------------------------+
//| Llamar después de CFractales::Actualizar().                      |
//| Devuelve true si hubo cambios en el dibujo.                      |
//+------------------------------------------------------------------+
bool CSetupAccel::Procesar(CFractales &niveles)
  {
   bool cambios = false;

//--- 1) ¿Se rompió alguna línea en esta llamada?
   int rotos[];
   const int n = niveles.NuevasRupturas(rotos);
   if(n > 0)
     {
      //--- Si se rompen varias a la vez, se toma la más alejada
      int    elegido = -1;
      SNivel mejor;
      ZeroMemory(mejor);
      for(int i = 0; i < n; i++)
        {
         SNivel c;
         if(!niveles.Nivel(rotos[i],c))
            continue;
         const bool masLejos = (c.tipo == NIVEL_MAXIMO) ? (c.precio > mejor.precio)
                                                         : (c.precio < mejor.precio);
         if(elegido < 0 || (c.tipo == mejor.tipo && masLejos))
           {
            elegido = rotos[i];
            mejor   = c;
           }
        }
      if(elegido >= 0)
        {
         if(m_estado == SETUP_RUPTURA)
            Cancelar("reinicio: se rompió otra línea");
         Activar(niveles,elegido);
         cambios = true;
        }
     }

   if(m_estado != SETUP_RUPTURA)
      return(cambios);

//--- 2) Seguimiento del precio tras la ruptura
   const double bid = SymbolInfoDouble(m_simbolo,SYMBOL_BID);
   if(bid <= 0.0)
      return(cambios);
   m_extremo = (m_dir == DIR_VENTA) ? MathMax(m_extremo,bid) : MathMin(m_extremo,bid);

//--- 3) Ruptura demasiado lejos => no es una barrida, es una ruptura real
   if(m_distMax > 0.0 && MathAbs(m_extremo - m_nivel.precio) > m_distMax)
     {
      Cancelar(StringFormat("invalidado: se alejó %.1f de la línea",MathAbs(m_extremo - m_nivel.precio)));
      return(true);
     }

//--- 4) El precio toca otra línea activa => reinicio
   const int total = niveles.Total();
   for(int k = 0; k < total; k++)
     {
      if(k == m_idxNivel)
         continue;
      SNivel o;
      if(!niveles.Nivel(k,o) || o.roto)
         continue;
      const bool toca = (o.tipo == NIVEL_MAXIMO) ? (bid >= o.precio) : (bid <= o.precio);
      if(toca)
        {
         Cancelar(StringFormat("reinicio: tocó otra línea (%s)",
                               DoubleToString(o.precio,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS))));
         return(true);
        }
     }
   return(cambios);
  }

//+------------------------------------------------------------------+
void CSetupAccel::Activar(CFractales &niveles,const int idx)
  {
   if(!niveles.Nivel(idx,m_nivel))
      return;
   m_idxNivel      = idx;
   m_estado        = SETUP_RUPTURA;
   m_dir           = (m_nivel.tipo == NIVEL_MAXIMO) ? DIR_VENTA : DIR_COMPRA;
   m_tiempoRuptura = m_nivel.tiempoRuptura;

//--- Extremo inicial: en modo cierre, la mecha de la vela que confirmó
//--- pudo ir más lejos que el precio actual. Se revisa en M1.
   m_extremo = SymbolInfoDouble(m_simbolo,SYMBOL_BID);
   const datetime desde = (niveles.Modo() == RUPTURA_CIERRE)
                          ? m_tiempoRuptura - PeriodSeconds(niveles.TFConfirmacion())
                          : m_tiempoRuptura;
   if(desde < TimeCurrent())
     {
      double p[];
      const int c = (m_dir == DIR_VENTA) ? CopyHigh(m_simbolo,PERIOD_M1,desde,TimeCurrent(),p)
                                         : CopyLow(m_simbolo,PERIOD_M1,desde,TimeCurrent(),p);
      for(int i = 0; i < c; i++)
         m_extremo = (m_dir == DIR_VENTA) ? MathMax(m_extremo,p[i]) : MathMin(m_extremo,p[i]);
     }

   PrintFormat("Accel: RUPTURA de %s %s => permiso activo, se busca %s",
               m_nivel.tipo == NIVEL_MAXIMO ? "máximo" : "mínimo",
               DoubleToString(m_nivel.precio,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)),
               m_dir == DIR_VENTA ? "VENTA" : "COMPRA");

//--- Dibujo: la línea rota resaltada + zona de permiso hacia la derecha
   const string resalte = Nombre("RES");
   const string zona    = Nombre("ZONA");
   const string texto   = Nombre("TXT");

   ObjectCreate(0,resalte,OBJ_TREND,0,m_nivel.tiempo,m_nivel.precio,m_tiempoRuptura,m_nivel.precio);
   ObjectSetInteger(0,resalte,OBJPROP_COLOR,m_colorActivo);
   ObjectSetInteger(0,resalte,OBJPROP_WIDTH,3);
   ObjectSetInteger(0,resalte,OBJPROP_RAY_RIGHT,false);

   ObjectCreate(0,zona,OBJ_TREND,0,m_tiempoRuptura,m_nivel.precio,
                m_tiempoRuptura + PeriodSeconds(PERIOD_M1),m_nivel.precio);
   ObjectSetInteger(0,zona,OBJPROP_COLOR,m_colorActivo);
   ObjectSetInteger(0,zona,OBJPROP_STYLE,STYLE_DASH);
   ObjectSetInteger(0,zona,OBJPROP_WIDTH,1);
   ObjectSetInteger(0,zona,OBJPROP_RAY_RIGHT,true);

   ObjectCreate(0,texto,OBJ_TEXT,0,m_tiempoRuptura,m_nivel.precio);
   ObjectSetString(0,texto,OBJPROP_TEXT,TextoSetup());
   ObjectSetInteger(0,texto,OBJPROP_COLOR,m_colorActivo);
   ObjectSetInteger(0,texto,OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,texto,OBJPROP_ANCHOR,m_dir == DIR_VENTA ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);

   string objs[3];
   objs[0] = resalte;
   objs[1] = zona;
   objs[2] = texto;
   for(int i = 0; i < 3; i++)
     {
      ObjectSetInteger(0,objs[i],OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,objs[i],OBJPROP_HIDDEN,true);
     }
  }

//+------------------------------------------------------------------+
void CSetupAccel::Cancelar(const string motivo)
  {
   PrintFormat("Accel: permiso cancelado (%s)",motivo);

   const string resalte = Nombre("RES");
   const string zona    = Nombre("ZONA");
   const string texto   = Nombre("TXT");

   ObjectSetInteger(0,resalte,OBJPROP_COLOR,m_colorFin);
   ObjectMove(0,zona,1,TimeCurrent(),m_nivel.precio);
   ObjectSetInteger(0,zona,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,zona,OBJPROP_COLOR,m_colorFin);
   ObjectSetString(0,texto,OBJPROP_TEXT,TextoSetup() + " | " + motivo);
   ObjectSetInteger(0,texto,OBJPROP_COLOR,m_colorFin);

   m_estado   = SETUP_ESPERANDO_RUPTURA;
   m_dir      = DIR_NINGUNA;
   m_idxNivel = -1;
  }

//+------------------------------------------------------------------+
string CSetupAccel::Nombre(const string sufijo) const
  {
   return(m_prefijo + IntegerToString((long)m_tiempoRuptura) + "_" + sufijo);
  }

//+------------------------------------------------------------------+
string CSetupAccel::TextoSetup() const
  {
   return(m_dir == DIR_VENTA ? "RUPTURA ARRIBA - busca VENTA" : "RUPTURA ABAJO - busca COMPRA");
  }

//+------------------------------------------------------------------+
string CSetupAccel::Estado() const
  {
   if(m_estado != SETUP_RUPTURA)
      return("Esperando ruptura de una línea");
   const int dig = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
   return(StringFormat("PERMISO ACTIVO: busca %s | línea %s rota %s | extremo %s",
                       m_dir == DIR_VENTA ? "VENTA" : "COMPRA",
                       DoubleToString(m_nivel.precio,dig),
                       TimeToString(m_tiempoRuptura,TIME_DATE | TIME_MINUTES),
                       DoubleToString(m_extremo,dig)));
  }

//+------------------------------------------------------------------+
void CSetupAccel::Limpiar()
  {
   ObjectsDeleteAll(0,m_prefijo);
   m_estado   = SETUP_ESPERANDO_RUPTURA;
   m_dir      = DIR_NINGUNA;
   m_idxNivel = -1;
  }

#endif // ACCEL_SETUP_MQH
//+------------------------------------------------------------------+
