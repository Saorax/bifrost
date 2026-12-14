package bh.platform
{
   import flash.utils.ByteArray;
   import flash.utils.Endian;

   public final class SolReader
   {
      private static const INDEX:RegExp = /^(0|[1-9][0-9]*)$/;

      private var b:ByteArray;
      private var strings:Array = [];
      private var objects:Array = [];
      private var traits:Array = [];

      public function SolReader(bytes:ByteArray)
      {
         b = bytes;
         b.endian = Endian.BIG_ENDIAN;
         b.position = 0;
      }

      public static function read(bytes:ByteArray) : Object
      {
         var r:SolReader = new SolReader(bytes);
         if(r.u8() != 0 || r.u8() != 191)
         {
            throw new Error("not a shared object file");
         }
         r.b.readUnsignedInt();
         if(r.b.readUTFBytes(4) != "TCSO")
         {
            throw new Error("not a shared object file");
         }
         r.b.position += 6;
         r.b.readUTFBytes(r.b.readUnsignedShort());
         var version:uint = r.b.readUnsignedInt();
         if(version != 3)
         {
            throw new Error("AMF" + version + " shared object files are not read");
         }
         var data:Object = {};
         while(r.b.bytesAvailable > 0)
         {
            var key:String = r.string();
            data[key] = r.value();
            if(r.b.bytesAvailable > 0)
            {
               r.u8();
            }
         }
         return data;
      }

      private function u8() : int
      {
         return b.readUnsignedByte();
      }

      private function u29() : int
      {
         var v:int = 0;
         for(var i:int = 0; i < 3; i++)
         {
            var c:int = u8();
            if((c & 128) == 0)
            {
               return v << 7 | c;
            }
            v = v << 7 | c & 127;
         }
         return v << 8 | u8();
      }

      private function string() : String
      {
         var h:int = u29();
         if((h & 1) == 0)
         {
            return strings[h >> 1];
         }
         var len:int = h >> 1;
         if(len == 0)
         {
            return "";
         }
         var s:String = b.readUTFBytes(len);
         strings.push(s);
         return s;
      }

      private function value() : *
      {
         var marker:int = u8();
         if(marker == 0 || marker == 1)
         {
            return null;
         }
         if(marker == 2)
         {
            return false;
         }
         if(marker == 3)
         {
            return true;
         }
         if(marker == 4)
         {
            var n:int = u29();
            return (n & 268435456) != 0 ? n - 536870912 : n;
         }
         if(marker == 5)
         {
            return b.readDouble();
         }
         if(marker == 6)
         {
            return string();
         }
         if(marker == 9)
         {
            return array();
         }
         if(marker == 10)
         {
            return object();
         }
         if(marker < 7 || marker > 17)
         {
            throw new Error("unknown AMF3 marker " + marker);
         }
         var h:int = u29();
         if((h & 1) == 0)
         {
            return objects[h >> 1];
         }
         var len:int = h >> 1;
         if(marker == 7 || marker == 11)
         {
            var text:String = b.readUTFBytes(len);
            objects.push(text);
            return text;
         }
         if(marker == 8)
         {
            var d:Date = new Date(b.readDouble());
            objects.push(d);
            return d;
         }
         if(marker == 12)
         {
            var bytes:ByteArray = new ByteArray();
            if(len > 0)
            {
               b.readBytes(bytes,0,len);
            }
            objects.push(bytes);
            return bytes;
         }
         u8();
         var i:int;
         if(marker == 17)
         {
            var dict:Object = {};
            objects.push(dict);
            for(i = 0; i < len; i++)
            {
               var k:* = value();
               dict[String(k)] = value();
            }
            return dict;
         }
         var list:Array = [];
         objects.push(list);
         if(marker == 16)
         {
            string();
         }
         for(i = 0; i < len; i++)
         {
            if(marker == 13)
            {
               list.push(b.readInt());
            }
            else if(marker == 14)
            {
               list.push(b.readUnsignedInt());
            }
            else if(marker == 15)
            {
               list.push(b.readDouble());
            }
            else
            {
               list.push(value());
            }
         }
         return list;
      }

      private function array() : *
      {
         var h:int = u29();
         if((h & 1) == 0)
         {
            return objects[h >> 1];
         }
         var count:int = h >> 1;
         var key:String = string();
         var i:int;
         if(key == "")
         {
            var dense:Array = [];
            objects.push(dense);
            for(i = 0; i < count; i++)
            {
               dense.push(value());
            }
            return dense;
         }
         var slot:int = objects.length;
         objects.push(null);
         var keys:Array = [];
         var values:Array = [];
         while(key != "")
         {
            keys.push(key);
            values.push(value());
            key = string();
         }
         var items:Array = [];
         for(i = 0; i < count; i++)
         {
            items.push(value());
         }
         var numeric:Boolean = true;
         for each(var name:String in keys)
         {
            if(!INDEX.test(name) || name.length >= 7)
            {
               numeric = false;
               break;
            }
         }
         if(numeric)
         {
            for(i = 0; i < keys.length; i++)
            {
               items[int(keys[i])] = values[i];
            }
            objects[slot] = items;
            return items;
         }
         var out:Object = {};
         objects[slot] = out;
         for(i = 0; i < keys.length; i++)
         {
            out[keys[i]] = values[i];
         }
         for(i = 0; i < count; i++)
         {
            out[String(i)] = items[i];
         }
         return out;
      }

      private function object() : *
      {
         var h:int = u29();
         if((h & 1) == 0)
         {
            return objects[h >> 1];
         }
         var t:Object;
         if((h & 2) == 0)
         {
            t = traits[h >> 2];
         }
         else
         {
            if((h & 4) != 0)
            {
               throw new Error("externalizable AMF3 objects are not read");
            }
            string();
            var sealed:Array = [];
            var count:int = h >> 4;
            for(var i:int = 0; i < count; i++)
            {
               sealed.push(string());
            }
            t = {"open":(h & 8) != 0,"sealed":sealed};
            traits.push(t);
         }
         var out:Object = {};
         objects.push(out);
         for each(var name:String in t.sealed)
         {
            out[name] = value();
         }
         if(t.open)
         {
            var key:String = string();
            while(key != "")
            {
               out[key] = value();
               key = string();
            }
         }
         return out;
      }
   }
}
