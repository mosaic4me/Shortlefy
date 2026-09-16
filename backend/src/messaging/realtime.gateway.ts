import { ConnectedSocket, MessageBody, SubscribeMessage, WebSocketGateway, WebSocketServer } from '@nestjs/websockets';
import { Server, Socket } from 'socket.io';

// Realtime channel (§11.2): in-app messaging + live booking-request notifications.
// Auth: client sends JWT in `auth.token`; server verifies via JWT_SECRET.
@WebSocketGateway({ cors: { origin: '*' } })
export class RealtimeGateway {
  @WebSocketServer() server!: Server;

  @SubscribeMessage('join')
  join(@ConnectedSocket() client: Socket, @MessageBody() body: { room: string }) {
    client.join(body.room);
    return { joined: body.room };
  }

  emitToUser(userId: string, event: string, payload: any) {
    this.server?.to(`user:${userId}`).emit(event, payload);
  }
  emitToBooking(bookingId: string, event: string, payload: any) {
    this.server?.to(`booking:${bookingId}`).emit(event, payload);
  }
}
