import { Module } from '@nestjs/common';
import { DatabaseModule } from './database/database.module';
import { AppController } from './app.controller';
import { AuthModule } from './auth/auth.module';
import { IdentityModule } from './identity/identity.module';
import { OwnersModule } from './owners/owners.module';
import { PropertiesModule } from './properties/properties.module';
import { BookingsModule } from './bookings/bookings.module';
import { PaymentsModule } from './payments/payments.module';
import { WalletModule } from './wallet/wallet.module';
import { JobsModule } from './jobs/jobs.module';
import { MessagingModule } from './messaging/messaging.module';
import { NotificationsModule } from './notifications/notifications.module';
import { ReviewsModule } from './reviews/reviews.module';
import { DisputesModule } from './disputes/disputes.module';
import { WishlistModule } from './wishlist/wishlist.module';
import { CollectionsModule } from './collections/collections.module';
import { AccountModule } from './account/account.module';
import { AdminModule } from './admin/admin.module';

@Module({
  controllers: [AppController],  imports: [DatabaseModule, AuthModule, IdentityModule, OwnersModule, PropertiesModule, BookingsModule, PaymentsModule, WalletModule, JobsModule, MessagingModule, NotificationsModule, ReviewsModule, DisputesModule, WishlistModule, CollectionsModule, AccountModule, AdminModule],
})
export class AppModule {}
