import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
const apiBase=String.fromEnvironment('API_URL',defaultValue:'https://lifequest.alesis.es');
Future<dynamic> api(String path,{String method='GET',Object? body}) async {
 final user=FirebaseAuth.instance.currentUser;
 if(user==null) throw Exception('Inicia sesión');
 final token=await user.getIdToken();
 final req=http.Request(method,Uri.parse('$apiBase$path'));
 req.headers.addAll({'Authorization':'Bearer $token','Content-Type':'application/json'});
 if(body!=null)req.body=jsonEncode(body);
 final res=await http.Response.fromStream(await req.send().timeout(const Duration(seconds:15)));
 if(res.statusCode>=400)throw Exception('Servidor ${res.statusCode}: ${res.body}');
 return jsonDecode(res.body);
}

String apiErrorMessage(Object e) {
 final text=e.toString();
 if(text.contains('Failed to fetch')||text.contains('ClientException')||text.contains('SocketException')||text.contains('TimeoutException')) return 'Servidor no disponible. Comprueba tu conexión e inténtalo de nuevo.';
 if(text.contains('Servidor 401')||text.contains('Servidor 403')) return 'No tienes autorización para esta operación. Comprueba tu sesión.';
 if(text.contains('Name taken')) return 'Ese nombre de usuario ya está ocupado.';
 if(text.contains('Invalid username')) return 'El nombre de usuario no es válido.';
 if(text.contains('Servidor 409')) return 'Hay cambios pendientes o un conflicto. Vuelve a sincronizar.';
 return 'No se pudo completar la operación. Inténtalo de nuevo.';
}
