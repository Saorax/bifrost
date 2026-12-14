package bh.platform
{
   import flash.filesystem.File;
   import flash.filesystem.FileMode;
   import flash.filesystem.FileStream;
   import flash.net.SharedObject;
   import flash.utils.ByteArray;
   import flash.utils.getDefinitionByName;

   public final class SaveCopy
   {
      public static const STORES:Array = ["sbSavedGameData","sbSavedGameDataP","sbSavedGameDataC","bhProfileData",
         "bhProfileDataP","bhProfileDataC","bhKeybinds","sbSavedData"];

      public static const MARKER:String = "live-copy.json";

      public static const LIVE:String = "AppData/Roaming/BrawlhallaAir/Local Store/#SharedObjects";

      private static const OLD_PREFIX:String = "bifrost_";

      private static const OLD_FOLDER:String = "Bifrost";

      public function SaveCopy()
      {
      }

      public static function run() : void
      {
         if(sharesLiveStore())
         {
            Platform.log("this copy uses the live game\'s own saves: nothing copied or moved");
            return;
         }
         moveOldSaves();
         try
         {
            var marker:File = File.applicationStorageDirectory.resolvePath(MARKER);
            if(marker.exists)
            {
               return;
            }
            var copied:Array = [];
            for each(var name:String in STORES)
            {
               var n:int = copy(name);
               if(n > 0)
               {
                  copied.push(name + " (" + n + " values)");
               }
            }
            var s:FileStream = new FileStream();
            s.open(marker,FileMode.WRITE);
            s.writeUTFBytes(JSON.stringify({"copied":copied,"at":new Date().toUTCString(),
               "note":"The live game\'s saves were copied into the rebuilt game\'s once. Delete this file to copy them again."},null,2));
            s.close();
            Platform.log("copied the live game\'s saves: " + (copied.length ? copied.join(", ") : "none found"));
         }
         catch(e:Error)
         {
            Platform.log("could not copy the live game\'s saves: " + e.message);
         }
      }

      public static function requestImport() : Boolean
      {
         try
         {
            var marker:File = File.applicationStorageDirectory.resolvePath(MARKER);
            if(marker.exists)
            {
               marker.deleteFile();
            }
            Platform.log("the live game\'s saves will be copied again at the next start (Options > MORE)");
            return true;
         }
         catch(e:Error)
         {
            Platform.log("could not set up the save import: " + e.message);
         }
         return false;
      }

      public static function importPending() : Boolean
      {
         try
         {
            return !File.applicationStorageDirectory.resolvePath(MARKER).exists;
         }
         catch(e:Error)
         {
         }
         return false;
      }

      private static function sharesLiveStore() : Boolean
      {
         try
         {
            getDefinitionByName("port.engine.Display");
            return false;
         }
         catch(e:Error)
         {
         }
         return Platform.dataFolder() == Platform.DATA_FOLDER;
      }

      private static function copy(name:String) : int
      {
         var file:File = File.userDirectory.resolvePath(LIVE + "/" + name + ".sol");
         if(!file.exists)
         {
            return 0;
         }
         var bytes:ByteArray = new ByteArray();
         var s:FileStream = new FileStream();
         s.open(file,FileMode.READ);
         s.readBytes(bytes);
         s.close();
         var live:Object = SolReader.read(bytes);
         var mine:SharedObject = SharedObject.getLocal(name,"/");
         var n:int = 0;
         for(var k:String in live)
         {
            mine.data[k] = live[k];
            n++;
         }
         if(n > 0)
         {
            mine.flush();
         }
         return n;
      }

      private static function moveOldSaves() : void
      {
         var moved:Array = [];
         var kept:Array = [];
         for each(var name:String in STORES)
         {
            try
            {
               var old:SharedObject = SharedObject.getLocal(OLD_PREFIX + name,"/");
               if(!hasData(old))
               {
                  continue;
               }
               var mine:SharedObject = SharedObject.getLocal(name,"/");
               if(hasData(mine))
               {
                  kept.push(OLD_PREFIX + name);
                  continue;
               }
               for(var k:String in old.data)
               {
                  mine.data[k] = old.data[k];
               }
               mine.flush();
               old.clear();
               moved.push(name);
            }
            catch(e:Error)
            {
               Platform.log("could not move the save " + OLD_PREFIX + name + ": " + e.message);
            }
         }
         try
         {
            var folder:File = File.applicationStorageDirectory.resolvePath(OLD_FOLDER);
            if(folder.exists && folder.isDirectory)
            {
               for each(var f:File in folder.getDirectoryListing())
               {
                  var target:File = File.applicationStorageDirectory.resolvePath(f.name);
                  if(target.exists)
                  {
                     kept.push(OLD_FOLDER + "/" + f.name);
                     continue;
                  }
                  f.moveTo(target);
                  moved.push(OLD_FOLDER + "/" + f.name);
               }
               if(folder.getDirectoryListing().length == 0)
               {
                  folder.deleteDirectory();
               }
            }
         }
         catch(e:Error)
         {
            Platform.log("could not move the old storage folder: " + e.message);
         }
         if(moved.length > 0)
         {
            Platform.log("moved saves out of the old separate-saves names: " + moved.join(", "));
         }
         if(kept.length > 0 && moved.length > 0)
         {
            Platform.log("left where they were (the new name already has data): " + kept.join(", "));
         }
      }

      private static function hasData(so:SharedObject) : Boolean
      {
         for(var k:String in so.data)
         {
            return true;
         }
         return false;
      }
   }
}
