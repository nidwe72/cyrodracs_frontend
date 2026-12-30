// An Image's address (renderables.md RN14.6; phase RIMG): a relative path
// names a file of the app's own server, the backend, not the web app's server.
import 'package:cyrodracs_frontend/widgets/rendered/rendered_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a relative path is resolved against the backend', () {
    expect(resolveImageUrl('/pictures/contact-11.png', base: 'http://localhost:8091'),
        'http://localhost:8091/pictures/contact-11.png');
    expect(resolveImageUrl('files/a.png', base: 'http://localhost:8091/'), 'http://localhost:8091/files/a.png');
    expect(resolveImageUrl('/pictures/a.png', base: 'https://demo.example.org/api'),
        'https://demo.example.org/pictures/a.png');
  });

  test('an https URL stays as it is', () {
    expect(resolveImageUrl('https://cdn.example.org/a.png', base: 'http://localhost:8091'),
        'https://cdn.example.org/a.png');
    expect(resolveImageUrl('HTTPS://cdn.example.org/a.png', base: 'http://localhost:8091'),
        'HTTPS://cdn.example.org/a.png');
  });

  test('the default base is the build\'s backend URL', () {
    expect(resolveImageUrl('/pictures/a.png'), 'http://localhost:8080/pictures/a.png');
  });
}
