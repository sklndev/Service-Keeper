# The source is public, and readable names make crash reports usable without a mapping file.
-dontobfuscate
-keepattributes SourceFile,LineNumberTable
# Started by name from the shell, see TaskOrder.restoreCommand.
-keep class me.skln.servicekeeper.TaskOrder { public static void main(java.lang.String[]); }
